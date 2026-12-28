(()=>{
      const q=s=>document.querySelector(s);
      const meta=k=>q('meta[property="'+k+'"],meta[name="'+k+'"]')?.content||'';
      if(document.readyState!=='complete'||/just a moment|checking your browser|verify you are human|access denied|attention required|安全验证|人机验证|请稍候|登录|请稍等|安全检查/i.test(document.title)||
         q('#challenge-running,#challenge-stage,form#challenge-form,input[type=password]'))return null;
      const content=q('article .entry-content,.post-content,.article-content,[itemprop=articleBody],article')||q('main,[role=main]');
      const title=(q('article h1,.entry-title,h1')?.innerText||meta('og:title')||document.title).trim().slice(0,160);
      const description=(meta('og:description')||meta('description')).slice(0,1000);
      const text=(content?.innerText||description).trim().slice(0,8000);
      if(!title||text.length<12||/checking your browser|verify you are human|正在验证您是否是真人|enable javascript and cookies/i.test(text.slice(0,400)))return null;
      const pics=Array.from((content||document).images||content?.querySelectorAll('img')||[])
        .filter(i=>i.naturalWidth>=160&&i.naturalHeight>=90&&!/avatar|icon|logo|qr[-_]?code|banner/i.test(i.currentSrc))
        .sort((a,b)=>b.naturalWidth*b.naturalHeight-a.naturalWidth*a.naturalHeight);
      const urls=[meta('og:image'),meta('twitter:image'),...pics.slice(0,5).map(i=>i.currentSrc)].filter(Boolean)
        .map(s=>{try{const u=new URL(s,location.href);if(/^https?:$/.test(u.protocol)&&!u.username&&!u.password&&u.href.length<=2048)return u.href}catch{}return ''}).filter(Boolean);
      const covers=Array.from(new Set(urls)).slice(0,3);
      const im=pics.find(i=>i.currentSrc===covers[0])||pics[0];
      let bitmap='';
      if(im)try{
        const c=document.createElement('canvas'),f=Math.min(1,1600/im.naturalWidth,1600/im.naturalHeight);
        c.width=im.naturalWidth*f;c.height=im.naturalHeight*f;
        c.getContext('2d').drawImage(im,0,0,c.width,c.height);
        const data=c.toDataURL('image/webp',.9);
        if(data.length<2100000)bitmap=data;
      }catch{}
      return {title,description,keywords:meta('keywords').slice(0,500),text,covers,bitmap,
        article:!!(content&&(q('article,.entry-title,h1')||meta('og:title'))||meta('og:title')&&description&&covers.length)};
    })()
