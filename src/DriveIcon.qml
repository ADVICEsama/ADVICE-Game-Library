import QtQuick

Canvas {
    id:badge
    property string provider:"other"
    implicitWidth:22;implicitHeight:22
    onProviderChanged:requestPaint()
    onPaint:{
        let c=getContext("2d")
        c.reset();c.scale(width/32,height/32)
        const p=provider
        c.fillStyle=({quark:"#336cff",baidu:"#2274fa",uc:"#e95b0d",mega:"#d92735",lanzou:"#1388d8"})[p]||"#455467"
        c.fillRect(0,0,32,32)
        c.strokeStyle="#ffffff";c.fillStyle="#ffffff";c.lineWidth=3.4;c.lineJoin="round";c.lineCap="round"
        function line(points){
            c.beginPath();c.moveTo(points[0],points[1])
            for(let i=2;i<points.length;i+=2)c.lineTo(points[i],points[i+1])
            c.stroke()
        }
        if(p==="quark"){
            c.beginPath();c.arc(15,15,9,0,Math.PI*2);c.stroke();line([17,17,25,25])
        }else if(p==="baidu"){
            c.beginPath();c.moveTo(16,9);c.bezierCurveTo(5,1,0,21,11,23);c.lineTo(21,23);c.bezierCurveTo(32,22,27,2,16,9);c.stroke()
            c.strokeStyle="#ff514e";line([13,13,19,17])
        }else if(p==="mega"){
            line([7,23,7,9,16,18,25,9,25,23])
        }else if(p==="uc"){
            c.lineWidth=3;line([5,10,5,20,9,23,13,20,13,10])
            c.beginPath();c.arc(23,16,6,-.8, .8,true);c.stroke()
        }else if(p==="lanzou"){
            line([6,9,6,23,25,23]);line([12,9,25,9,13,17,25,17])
        }else{
            line([5,10,12,10,15,13,27,13,27,24,5,24,5,10])
        }
    }
}
