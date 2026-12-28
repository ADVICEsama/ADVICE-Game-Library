# 第三方组件与发布前核对

本文件记录本地 Alpha 的依赖，尚未完成对外发行审查。各组件适用其自身许可。

| 组件 | 用途与状态 |
| --- | --- |
| Qt 6.8.3 | Qt Core、Gui、Quick、QML、Network、Concurrent 与插件等。发布前按实际打包模块核对各许可、源码获取途径与重新链接说明。参见 https://doc.qt.io/qt-6/licensing.html |
| Microsoft Edge WebView2 SDK 1.0.4443.33 | Windows 内嵌网页。使用静态加载器，另需系统 WebView2 Runtime。核对 NuGet 包中的许可。 |
| Microsoft Visual C++ 2022 | Windows x64 运行库来自 VC143.CRT。按构建者的适用许可核对可再分发文件。 |
| Android SDK、NDK、Qt Android | 构建工具不放入仓库。发布前核对运行库、Java 组件与原生库的声明。 |
| 项目图形 | 应用图标使用项目方提供的粉发头像。分享图使用项目方提供的横版 SVG 渲染出的 PNG，不包含 SVG 内嵌的字体文件。地形纹理、图标路径与分类模板来自旧工程，正式发布前逐项确认来源与授权。 |
| QR Code generator | Project Nayuki，MIT 许可。原文如下。 |

QR Code generator library (C++)

Copyright (c) Project Nayuki. (MIT License)
https://www.nayuki.io/page/qr-code-generator-library

Permission is hereby granted, free of charge, to any person obtaining a copy of
this software and associated documentation files (the "Software"), to deal in
the Software without restriction, including without limitation the rights to
use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of
the Software, and to permit persons to whom the Software is furnished to do so,
subject to the following conditions:
- The above copyright notice and this permission notice shall be included in
  all copies or substantial portions of the Software.
- The Software is provided "as is", without warranty of any kind, express or
  implied, including but not limited to the warranties of merchantability,
  fitness for a particular purpose and noninfringement. In no event shall the
  authors or copyright holders be liable for any claim, damages or other
  liability, whether in an action of contract, tort or otherwise, arising from,
  out of or in connection with the Software or the use or other dealings in the
  Software.
