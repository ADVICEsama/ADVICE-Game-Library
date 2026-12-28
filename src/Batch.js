// Excel quotes cells containing tabs, line breaks or quotes. Keep empty cells in place.
function table(text) {
    let rows=[], row=[], value="", quoted=false
    for(let i=0;i<text.length;i++){
        const c=text[i]
        if(quoted){
            if(c!=='"')value+=c
            else if(text[i+1]==='"'){value+='"';i++}
            else quoted=false
        }else if(c==='"'&&!value)quoted=true
        else if(c==='\t'||c==='\n'){
            row.push(value);value=""
            if(c==='\n'){rows.push(row);row=[]}
        }else value+=c
    }
    if(quoted)throw Error("单元格引号未闭合")
    row.push(value);rows.push(row)
    return rows.filter(r=>r.some(v=>v.trim()))
}
function issue(row) {
    if(!String(row.name||"").trim())return {field:"name",message:"请填写游戏名称"}
    if(!String(row.legacyId||"").trim())return {field:"number",message:"请填写游戏编号"}
    if(row.rating!=null&&row.rating!==""&&(!Number.isFinite(Number(row.rating))||Number(row.rating)<0||Number(row.rating)>10))
        return {field:"rating",message:"评分应为 0 到 10，未评分请留空"}
    const previews=row.previewUrls||[]
    if(previews.length>80)return {field:"images",message:"预览图最多 80 张，请减少图片链接"}
    const valid=u=>/^https?:\/\/[^\s/?#]+(?:[/?#]\S*)?$/i.test(u)
    if(row.website&&!valid(row.website))return {field:"website",message:"请填写完整的游戏详情网址，或留空"}
    if(row.remoteCover&&!valid(row.remoteCover))return {field:"images",message:"请检查第一张封面的网址"}
    for(let i=0;i<previews.length;i++)if(!valid(previews[i]))
        return {field:"images",message:"请检查第 "+(i+1)+" 张预览图的网址"}
    const links=row.links||[]
    for(let i=0;i<links.length;i++)if(!valid(links[i].url||links[i].u||""))
        return {field:"links",message:"请检查其他链接第 "+(i+1)+" 条，填写完整网址"}
    return null
}
function invalid(row) {
    const problem=issue(row)
    return problem?problem.message:""
}
function tags(s){return s.split(/[，,、;；\s]+/).filter(Boolean)}
// Support compact pasted tables separately from the 14-column Excel template.
function sheet(source) {
    // A divider inside an Excel quoted note is part of that cell.
    const header=/^(?:\uFEFF)?[ \t]*(?:编号|游戏编号|id)[ \t]+(?:名称|游戏名|游戏名称|名字)(?:[ \t]|$)/im.test(source)
    if(header)return true
    const numbered=/^(?:\uFEFF)?[ ]*#?(?:[a-z][\w-]*)?\d+[\w.-]*\t[^\t\n]+/im.test(source)
    if(!numbered)return false
    if(!/^---+[ \t]*$/m.test(source))return true
    try{return !table(source).some(r=>r.length===1&&/^---+\s*$/.test(r[0]))}
    catch(e){return true}
}
// Compare complete drafts. Empty editor defaults do not make a new game.
// Keep notes, image paths and manually edited fields in the comparison.
function signature(row) {
    let parts=[]
    for(const key of Object.keys(row).sort()){
        let value=row[key]
        if(key==="reason"||key==="id"||value==null||value===""||value===false||
           (Array.isArray(value)&&!value.length)||(key==="source"&&value==="S1"))continue
        parts.push([key,value])
    }
    return JSON.stringify(parts)
}
function additions(text,current,allowDuplicates){
    const report={},list=parse(text,report)
    const seen=new Set(allowDuplicates?[]:current.map(signature))
    let fresh=[],skipped=report.duplicates?.length||0
    for(let item of list){
        let key=signature(item)
        if(!allowDuplicates&&seen.has(key)){skipped++;continue}
        seen.add(key);fresh.push(item)
    }
    return {fresh,skipped,custom:report.custom||[]}
}
function parse(source,report) {
    let text=source.replace(/\r\n?/g,"\n"),entries=[]
    text=text.replace(/^\uFEFF/,"")
    if(/^[ ]*(?:编号|游戏编号|id) +(?:名称|游戏名|游戏名称|名字) +(?:游戏类型|类型|玩法)(?: +(?:管理员)?备注)? *$/im.test(text)&&!text.includes("\t")){
        text=text.split("\n").map(line=>{
            if(!line.trim())return ""
            if(/^\s*(编号|游戏编号|id) +/i.test(line))return "编号\t名称\t类型\t备注"
            let m=line.match(/^\s*#?(\d+) +(.+?) +((?:a?rpg|rrpg|slg|act|adv|asmr|stg|fps|avg|galgame))(?= |$) *(.*)$/i)
            if(!m)throw Error("无法区分名称和类型，请使用制表符分列："+line.slice(0,28))
            return m.slice(1).join("\t")
        }).join("\n")
    }
    if(text.includes("\t")&&(!/^---+[ \t]*$/m.test(text)||sheet(text))){
        let rows=table(text),compact=null
        const seen=new Set(),duplicates=[],custom=new Set()
        for(let i=0;i<rows.length;i++){
            let row=rows[i],col=n=>(row[n]||"").trim()
            if(/^(编号|游戏编号|id)$/i.test(col(0))&&/^(名称|游戏名|游戏名称|名字)$/.test(col(1))){
                compact=row.slice(2).every(x=>!x.trim())?null:/^(游戏类型|类型|玩法|玩法标签)$/.test(col(2))&&row.slice(4).every(x=>!x.trim())
                if(compact&&col(3)&&!/^(备注|管理员备注|说明)$/.test(col(3)))throw Error("第 "+(i+1)+" 行第四列应为备注")
                continue
            }
            if(row.length>14)throw Error("第 "+(i+1)+" 行超过 14 列，请核对表格")
            if(!col(0)||!col(1))throw Error("第 "+(i+1)+" 行缺少编号或名称")
            const short=compact===true||(compact===null&&row.length<=4&&!/^https?:\/\//i.test(col(2)))
            if(short){
                if(row.length>4&&row.slice(4).some(x=>x.trim()))throw Error("第 "+(i+1)+" 行超过四列，请核对表格")
                const id=col(0).replace(/^#(?=\d+$)/,""),note=row[3]||""
                const key=JSON.stringify([id,col(1),col(2),note])
                if(seen.has(key)){duplicates.push(id);continue}
                seen.add(key)
                const genres=tags(col(2)).map(t=>{
                    if(/^(a?rpg|slg|act|adv|asmr|stg|fps|avg|rts|ftg|tps|spg|roguelike)$/i.test(t))return t.toUpperCase()
                    if(/^[a-z]+$/i.test(t))custom.add(t)
                    return t
                })
                entries.push({legacyId:id,name:col(1),genres,note,summary:"",platform:/双端|雙端|双平台/.test(note)&&!/(仅|只有|只支持)\s*(安卓|PC)/i.test(note)?"both":""})
                continue
            }
            const score=col(8)===""?null:Number(col(8))
            if(score!==null&&!(score>=0&&score<=10))throw Error("第 "+(i+1)+" 行评分需为 0 到 10")
            let links=col(12).split(/[;；\n]+/).filter(s=>s.trim()).map(s=>{
                let p=s.indexOf("|")
                return {title:p<0?"":s.slice(0,p).trim(),url:s.slice(p+1).trim()}
            })
            entries.push({legacyId:col(0),name:col(1),website:col(2),genres:tags(col(3)),styles:tags(col(4)),
                features:tags(col(5)),themes:tags(col(6)),note:col(7),rating:score,aliases:col(9).split(/[，,;；\n]+/).map(s=>s.trim()).filter(Boolean),
                extraTags:tags(col(10)),summary:row[11]||"",links:links,remoteCover:col(13)})
        }
        if(report){
            report.duplicates=duplicates
            report.custom=Array.from(custom)
        }
        if(!entries.length)throw Error("表头下没有游戏记录")
    }else{
        const chunks=/^---+[ \t]*$/m.test(text)?text.split(/^---+[ \t]*$/m):text.split("\n")
        for(let chunk of chunks){
            let [line,...rest]=chunk.replace(/^\n+|\n+$/g,"").split("\n")
            if(!line.trim())continue
            let m=line.trim().match(/^#?([^\s,，|]+)[\s,，|]+(.+)$/)
            if(!m)throw Error("第 "+(entries.length+1)+" 项无法拆分，请核对编号和名称")
            entries.push({legacyId:m[1],name:m[2].trim(),summary:rest.join("\n")})
        }
    }
    return entries
}
