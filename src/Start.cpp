#include <windows.h>
#include <filesystem>
#include <string>
int WINAPI wWinMain(HINSTANCE,HINSTANCE,LPWSTR args,int){
    wchar_t file[32768];
    if(!GetModuleFileNameW(nullptr,file,32768))return 1;
    auto root=std::filesystem::path(file).parent_path().parent_path();
    auto home=root/L"开发项目";
    if(!std::filesystem::is_regular_file(home/L"猫猫游戏库.exe"))home=root/L"管理程序";
    auto target=home/L"猫猫游戏库.exe";
    bool test=std::wstring(args)==L"--qa-launch";
    std::wstring cmd=L"\""+target.wstring()+L"\"";
    if(test)cmd+=L" --qa-launch";
    STARTUPINFOW si{sizeof(si)};PROCESS_INFORMATION pi{};
    if(!CreateProcessW(target.c_str(),cmd.data(),nullptr,nullptr,FALSE,0,nullptr,home.c_str(),&si,&pi)){
        if(!test)MessageBoxW(nullptr,L"找不到管理端，请将「游戏数据」与「开发项目」或便携版「管理程序」放在同一目录。",L"猫猫游戏库",MB_ICONERROR);
        return 2;
    }
    DWORD status=0;
    if(test){
        if(WaitForSingleObject(pi.hProcess,10000)!=WAIT_OBJECT_0||!GetExitCodeProcess(pi.hProcess,&status))status=3;
    }
    CloseHandle(pi.hThread);CloseHandle(pi.hProcess);return int(status);
}
