# The share mark is separate from the app avatar.
param(
    [Parameter(Mandatory)][string]$Horizontal,
    [Parameter(Mandatory)][string]$Directory,
    [string]$Playwright='playwright'
)
$ErrorActionPreference='Stop'
if(Test-Path -LiteralPath $Directory){throw "Choose a new directory for the rendered artwork."}
$dest=[IO.Directory]::CreateDirectory($Directory).FullName
@'
const {chromium}=require(process.argv[2]);
const fs=require('node:fs'),path=require('node:path');
(async()=>{
 const browser=await chromium.launch({channel:'chrome',headless:true});
 try{
   const page=await browser.newPage({deviceScaleFactor:1});
   await page.route('**/*',r=>r.abort());
   async function render(file){
     const svg=fs.readFileSync(file,'utf8').replace(/^[^<]*<\?xml[^>]*>/,'');
     if(/<script|<foreignObject|onload\s*=/i.test(svg))throw Error('Expected static SVG');
     await page.setContent('<style>body{margin:0}svg{display:block;width:100%;height:100%}</style>'+svg);
     await page.evaluate(async ()=>{
       const b=document.querySelector('svg').viewBox.baseVal;
       if(b.width/b.height!==4)throw Error('Unexpected aspect ratio');
       await document.fonts.ready;
       if(!Array.from(document.fonts).some(f=>f.family==='EndfieldFont'&&f.status==='loaded'))throw Error('Missing embedded Chinese font');
     });
     await page.setViewportSize({width:2048,height:512});
     await page.screenshot({path:path.join(process.argv[4],'share-logo.png')});
   }
   await render(process.argv[3]);
 }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
'@ | node - $Playwright (Resolve-Path -LiteralPath $Horizontal).Path $dest
if($LASTEXITCODE){throw 'SVG rendering failed'}
