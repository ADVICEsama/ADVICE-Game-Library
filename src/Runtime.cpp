#define NOMINMAX
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <compressapi.h>
#include <bcrypt.h>
#include <shlobj.h>
#include <shellapi.h>
#include <filesystem>
#include <array>
#include <vector>
#include <string>
#include <fstream>
#include <stdexcept>
#include <algorithm>
#include <cwctype>
#include <atomic>
#include <future>
namespace fs=std::filesystem;
using namespace std;
using Bytes=vector<unsigned char>;
using Digest=array<unsigned char,32>;
struct Failure{DWORD code;int line;wstring path{};};
#define check(ok) do{if(!(ok))throw Failure{GetLastError(),__LINE__};}while(0)
static Digest sha256(const unsigned char* data,size_t n){
    static const auto alg=[](){
        BCRYPT_ALG_HANDLE handle=nullptr;
        check(BCryptOpenAlgorithmProvider(&handle,BCRYPT_SHA256_ALGORITHM,nullptr,0)>=0);
        return handle;
    }();
    Digest result{};
    check(BCryptHash(alg,nullptr,0,const_cast<PUCHAR>(data),ULONG(n),result.data(),32)>=0);
    return result;
}
static Bytes readAll(const fs::path &path){
    auto len=fs::file_size(path);
    check(len<100*1024*1024);
    Bytes buf(size_t(len),0);
    ifstream f(path,ios::binary);
    check(bool(f.read(reinterpret_cast<char*>(buf.data()),len)));
    return buf;
}
static void emitFile(const fs::path &path,const Bytes& data){
    ofstream f(path,ios::binary|ios::trunc);
    f.write(reinterpret_cast<const char*>(data.data()),data.size());
    f.close();check(bool(f));
}
struct Entry{DWORD nameLen,size,compressed;Digest digest;};
#ifdef PACK_RUNTIME
static void append(Bytes& bytes,const void *data,size_t len){
    auto s=static_cast<const unsigned char*>(data);
    bytes.insert(bytes.end(),s,s+len);
}
int wmain(int argc,wchar_t **argv){
    try{
        check(argc==5);
        fs::path root(argv[1]);
        COMPRESSOR_HANDLE zip;check(CreateCompressor(COMPRESS_ALGORITHM_LZMS,nullptr,&zip));
        Bytes bundle;
        auto add=[&](const fs::path& path,wstring name){
            auto bytes=readAll(path);SIZE_T length=0;
            Bytes packed(bytes.size()+bytes.size()/4+65536);
            bool ok=!bytes.empty()&&Compress(zip,bytes.data(),bytes.size(),packed.data(),packed.size(),&length);
            if(!ok||length>=bytes.size()){length=bytes.size();packed=bytes;}
            Entry record{DWORD(name.size()*2),DWORD(bytes.size()),DWORD(length),sha256(bytes.data(),bytes.size())};
            append(bundle,&record,sizeof(record));append(bundle,name.data(),record.nameLen);
            if(length)append(bundle,packed.data(),length);
        };
        add(fs::path(argv[4]),L"Viewer.exe");
        for(auto &e:fs::directory_iterator(root)){
            auto p=e.path();
            if(p.extension()==L".dll"&&p.filename()!=L"Qt6Concurrent.dll")add(p,p.filename());
        }
        for(auto dir:{L"qml",L"platforms",L"imageformats",L"tls",L"networkinformation",L"iconengines",L"generic",L"licenses"})
            if(fs::is_directory(root/dir))for(auto &e:fs::recursive_directory_iterator(root/dir))
                if(e.is_regular_file()){
                    // The deployed Basic plugin embeds its QML. Keep qmldir and native plugins.
                    auto ext=e.path().extension();
                    if(ext==L".qmltypes"||ext==L".qml")continue;
                    add(e.path(),fs::relative(e.path(),root).wstring());
                }
        CloseCompressor(zip);
        auto digest=sha256(bundle.data(),bundle.size());
        bundle.insert(bundle.begin(),digest.begin(),digest.end());
        check(CopyFileW(argv[2],argv[3],FALSE));
        auto update=BeginUpdateResourceW(argv[3],FALSE);check(update!=nullptr);
        if(!UpdateResourceW(update,RT_RCDATA,MAKEINTRESOURCEW(110),0,bundle.data(),DWORD(bundle.size()))){
            EndUpdateResourceW(update,TRUE);return 2;
        }
        check(EndUpdateResourceW(update,FALSE));return 0;
    }catch(...){return 1;}
}
#else
static void ensureDir(const fs::path& dir){
    auto attrs=GetFileAttributesW(dir.c_str());
    if(attrs==INVALID_FILE_ATTRIBUTES){
        if(!CreateDirectoryW(dir.c_str(),nullptr)&&GetLastError()!=ERROR_ALREADY_EXISTS)
            throw Failure{GetLastError(),__LINE__,dir.wstring()};
        attrs=GetFileAttributesW(dir.c_str());
    }
    if(attrs==INVALID_FILE_ATTRIBUTES||!(attrs&FILE_ATTRIBUTE_DIRECTORY)||(attrs&FILE_ATTRIBUTE_REPARSE_POINT))
        throw Failure{ERROR_DIRECTORY,__LINE__,dir.wstring()};
}
static fs::path runtime(bool defaultTest,int location,const fs::path &file){
    auto r=FindResourceW(nullptr,MAKEINTRESOURCEW(110),RT_RCDATA);check(r!=nullptr);
    auto p=static_cast<const unsigned char*>(LockResource(LoadResource(nullptr,r)));
    auto end=p+SizeofResource(nullptr,r);check(p&&end-p>32);
    wstring id;
    const wchar_t *hex=L"0123456789abcdef";
    for(int i=0;i<16;++i){id+=hex[p[i]>>4];id+=hex[p[i]&15];}
    if(defaultTest)id+=L"-default-test";

    p+=32;
    fs::path base;
    if(location==2){
        // Portable fallback for profiles without a writable AppData directory.
        base=file.parent_path();
        auto drive=base.root_path();
        if(GetDriveTypeW(drive.c_str())!=DRIVE_FIXED)throw Failure{ERROR_BAD_PATHNAME,__LINE__,base.wstring()};
        ensureDir(base);
        base/=L"MaoMaoViewer.runtime";ensureDir(base);
    }else{
        PWSTR folder=nullptr;auto hr=SHGetKnownFolderPath(FOLDERID_LocalAppData,0,nullptr,&folder);
        if(FAILED(hr))throw Failure{DWORD(HRESULT_CODE(hr)),__LINE__};
        base=folder;CoTaskMemFree(folder);
        if(location==1){
            base/=L"Temp";ensureDir(base);
            base/=L"MaoMaoOpen-Viewer";ensureDir(base);
        }else{
            base/=L"MaoMaoOpen";ensureDir(base);
            base/=L"Viewer";ensureDir(base);
        }
    }
    base/=id;ensureDir(base);
    struct Task{Entry entry;fs::path path;const unsigned char *data;};
    vector<Task> queue;
    while(p<end){
        Entry e;check(end-p>=sizeof(e));memcpy(&e,p,sizeof(e));p+=sizeof(e);
        check(e.nameLen&&e.nameLen%2==0&&e.nameLen<2048&&e.size<100*1024*1024&&e.compressed<=e.size&&end-p>=e.nameLen+e.compressed);
        wstring rel(e.nameLen/2,0);memcpy(rel.data(),p,e.nameLen);p+=e.nameLen;
        check(rel.find(L"..")==wstring::npos&&rel.find(L':')==wstring::npos&&!fs::path(rel).has_root_path());
        queue.push_back({e,rel,p});
        p+=e.compressed;
    }
    // Avoid a long tail on the largest Qt libraries. Two workers bound CPU and scratch space.
    sort(queue.begin(),queue.end(),[](const Task &a,const Task &b){return a.entry.size>b.entry.size;});
    atomic_size_t next{0};
    auto unpack=[&]{
      struct Decoder {
        DECOMPRESSOR_HANDLE handle=nullptr;
        Decoder(){check(CreateDecompressor(COMPRESS_ALGORITHM_LZMS,nullptr,&handle));}
        ~Decoder(){CloseDecompressor(handle);}
      } decoder;
      for(;;){
        const size_t index=next.fetch_add(1);
        if(index>=queue.size())break;
        const auto &[e,rel,p]=queue[index];
        auto path=base/rel;
        bool valid=false;
        auto dir=base;
        for(auto &part:fs::path(rel).parent_path()){dir/=part;ensureDir(dir);}
        WIN32_FILE_ATTRIBUTE_DATA meta{};
        if(GetFileAttributesExW(path.c_str(),GetFileExInfoStandard,&meta)
           &&!(meta.dwFileAttributes&(FILE_ATTRIBUTE_REPARSE_POINT|FILE_ATTRIBUTE_DIRECTORY))
           &&meta.nFileSizeHigh==0&&meta.nFileSizeLow==e.size){
            auto local=readAll(path);
            valid=sha256(local.data(),local.size())==e.digest;
        }
        if(!valid){
            Bytes data(e.size);SIZE_T n=0;
            if(e.size==e.compressed){if(e.size)memcpy(data.data(),p,e.size);}
            else check(Decompress(decoder.handle,const_cast<PUCHAR>(p),e.compressed,data.data(),e.size,&n)&&n==e.size);
            check(sha256(data.data(),data.size())==e.digest);
            fs::path tmp=path.wstring()+L"."+to_wstring(GetCurrentProcessId())+L"."+to_wstring(GetTickCount64())+L".tmp";
            HANDLE h=CreateFileW(tmp.c_str(),GENERIC_WRITE,0,nullptr,CREATE_NEW,FILE_ATTRIBUTE_NORMAL,nullptr);
            if(h==INVALID_HANDLE_VALUE)throw Failure{GetLastError(),__LINE__,tmp.wstring()};
            DWORD written=0;
            const auto err=WriteFile(h,data.data(),e.size,&written,nullptr)?ERROR_SUCCESS:GetLastError();
            CloseHandle(h);
            if(err||written!=e.size){
                DeleteFileW(tmp.c_str());
                throw Failure{err?err:ERROR_WRITE_FAULT,__LINE__,tmp.wstring()};
            }
            if(!MoveFileExW(tmp.c_str(),path.c_str(),MOVEFILE_REPLACE_EXISTING)){
                DeleteFileW(tmp.c_str());auto other=readAll(path);check(sha256(other.data(),other.size())==e.digest);
            }
        }
      }
    };
    auto other=async(launch::async,unpack);
    unpack();
    other.get();
    return base;
}
int WINAPI wWinMain(HINSTANCE,HINSTANCE,LPWSTR,int){
    auto started=GetTickCount64();
    int argc=0;
    auto argv=CommandLineToArgvW(GetCommandLineW(),&argc);
    bool test=argc>1&&wstring(argv[1])==L"--self-test";
    bool defaultTest=argc>1&&wstring(argv[1])==L"--bench-default";
    bool bench=defaultTest||(argc>1&&wstring(argv[1])==L"--bench");
    const bool altTest=test&&argc>2&&wstring(argv[2])==L"--test-alt";
    LocalFree(argv);
    wstring first;
    for(int attempt=0;attempt<3;++attempt)try{
        if(!attempt&&altTest)throw Failure{ERROR_ACCESS_DENIED,__LINE__};
        wchar_t file[32768];check(GetModuleFileNameW(nullptr,file,32768)>0);
        auto base=runtime(defaultTest,attempt,file);
        auto unpacked=GetTickCount64();auto exe=base/L"Viewer.exe";
        wstring cmd=L"\""+exe.wstring()+L"\" --bundle \""+wstring(file)+L"\"";
        if(test)cmd+=L" --self-test";
        if(bench)cmd+=(defaultTest?L" --bench --started ":L" --bench --lite --started ")+to_wstring(started)+L" --unpacked "+to_wstring(unpacked);
        STARTUPINFOW si{};si.cb=sizeof(si);PROCESS_INFORMATION pi{};
        if(!CreateProcessW(exe.c_str(),cmd.data(),nullptr,nullptr,FALSE,0,nullptr,base.c_str(),&si,&pi))throw Failure{GetLastError(),__LINE__,exe.wstring()};
        CloseHandle(pi.hThread);
        DWORD code=0;
        if(test||bench){
            WaitForSingleObject(pi.hProcess,INFINITE);GetExitCodeProcess(pi.hProcess,&code);
        }
        CloseHandle(pi.hProcess);return code;
    }catch(...){
        DWORD error=0;int step=0;wstring path;
        try{throw;}catch(const Failure &e){step=e.line;error=e.code;path=e.path;}
        catch(const fs::filesystem_error &e){error=e.code().value();path=e.path1().wstring();}catch(...){}
        wstring msg=attempt==2?L"程序目录":attempt?L"临时目录":L"本地目录";
        if(step)msg+=L" · 步骤 "+to_wstring(step);
        if(error)msg+=L" · Windows "+to_wstring(error);
        if(!path.empty())msg+=L"\n"+path;
        wchar_t detail[512]{};
        if(error&&FormatMessageW(FORMAT_MESSAGE_FROM_SYSTEM|FORMAT_MESSAGE_IGNORE_INSERTS,nullptr,error,0,detail,512,nullptr))msg+=wstring(L"\n")+detail;
        if(attempt<2){first+=msg+L"\n";continue;}
        msg=L"无法启动 Windows 观众版。\n"+first+L"\n"+msg+L"\n可改用完整文件夹版，解压后运行猫猫游戏库.exe。";
        if(test||bench){
            auto h=GetStdHandle(STD_ERROR_HANDLE);
            if(h&&h!=INVALID_HANDLE_VALUE){
                string log(msg.size()*4,0);
                auto n=WideCharToMultiByte(CP_UTF8,0,msg.data(),int(msg.size()),log.data(),int(log.size()),nullptr,nullptr);
                DWORD written=0;WriteFile(h,log.data(),n,&written,nullptr);
            }
        }
        if(!test&&!bench)MessageBoxW(nullptr,msg.c_str(),L"猫猫游戏库",MB_ICONERROR);
        return 91;
    }
    return 91;
}
#endif
