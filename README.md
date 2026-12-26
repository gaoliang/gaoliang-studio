# 高亮一下 · Gaoliang Studio

我做交互设计、原型和 3D 动效。这里收录了 7 件作品的生成代码、必要素材和 [作品展示页](docs/)。

**项目定制与商业授权**　[gaoliangim@gmail.com](mailto:gaoliangim@gmail.com)

- 想做一个新项目，可以发我产品截图、想实现的交互和期望交付时间。
- 需要商业使用已有作品，请说明作品名、用途、平台、期限和修改需求。

## 使用许可

© 2026 高亮一下（gaoliang） · [CC BY-NC 4.0 署名—非商业性使用](https://creativecommons.org/licenses/by-nc/4.0/deed.zh-hans) · [协议全文](LICENSE)

本仓库中由高亮一下享有授权权利的原创内容统一采用 CC BY-NC 4.0，包括全部源代码、脚本、着色器、网站代码、文档、生成的 Blender 工程、模型、材质、动画、音效、视频和封面。高亮一下的 Logo 和品牌标识（含 `docs/mark.png`）不在许可范围内。第三方素材、字体、软件及商标按其各自条款处理。

欢迎非商业使用、复制、修改和再分发。分享原作或改编版时，请适当署名，保留原有的版权及许可说明、原作链接和修改记录，附上协议链接并标明改动。请勿暗示作者为你的使用背书，也不要对他人行使本许可赋予的权利另加限制。

商业使用请事先联系 [gaoliangim@gmail.com](mailto:gaoliangim@gmail.com) 另行取得授权。项目定制的交付范围和权利归属由双方另行约定。

## Blender

仓库保留生成脚本，运行后会在本地生成 6 个可编辑场景。使用 Blender 5.3.1，在仓库根目录运行下列命令。每条命令可以独立执行，再次运行会覆盖同名场景，请先另存手工修改。针线进度条使用 macOS 系统字体 DIN Alternate Bold。部分指针、文字和音效在后期加入，相关脚本随工程保留。

| 作品 | 脚本与参数 | 生成文件 |
| --- | --- | --- |
| 朝露开关 | [garden.py](moss/garden.py) | `moss/Dew.blend` |
| 苔藓复苏 | [build.py](moss/revival/build.py) `-- 01` | `moss/revival/01/Dew.blend` |
| 裂土新芽 | [build.py](moss/revival/build.py) `-- 02` | `moss/revival/02/Dew.blend` |
| 针线进度条 | [build.py](stitch/build.py) | `stitch/Satin.blend` |
| 石墩开关 | [build.py](bollard/touch/build.py) | `bollard/touch/Touch.blend` |
| 日全食开关 | [build.py](eclipse/build.py) | `eclipse/Umbra.blend` |

```bash
BLENDER="/Applications/Blender.app/Contents/MacOS/Blender"
"$BLENDER" -b --factory-startup --python-exit-code 1 -P moss/garden.py
"$BLENDER" -b --factory-startup --python-exit-code 1 -P moss/revival/build.py -- 01
"$BLENDER" -b --factory-startup --python-exit-code 1 -P moss/revival/build.py -- 02
"$BLENDER" -b --factory-startup --python-exit-code 1 -P stitch/build.py
"$BLENDER" -b --factory-startup --python-exit-code 1 -P bollard/touch/build.py
"$BLENDER" -b --factory-startup --python-exit-code 1 -P eclipse/build.py
```

## macOS

在 Mac 上使用 Xcode 命令行工具。天气与播放器还需要 Node.js，首次构建会通过 [雨声脚本](native/rain-audio.js) 生成本地音频。两个原生玻璃项目面向 macOS 26 及以上。演示数据为模拟值，算力小票不读取真实用量。

| 作品 | 核心代码 | 构建命令 |
| --- | --- | --- |
| 天气之窗 | [维港双雨刮](native/Weather.swift) · [东京除霜与巴黎雾窗](native/Season.swift) · [着色器](native/Season.metal) | `bash native/weather.sh` |
| 镰仓夜雨 | [播放器](native/Rain.swift) · [雨滴](native/Water.swift) · [积水](native/Runoff.swift) | `bash native/build.sh` |
| 算力便利店 | [菜单栏](press/Press.swift) · [纸张](press/Press.metal) | `bash press/build.sh` |

## 展示页

[docs](docs/) 单独存放公开展示所需的页面、播放副本、封面与许可。仅以该目录为静态站点根目录。可用 `python3 -m http.server 8011 --bind 127.0.0.1 --directory docs` 查看页面。原片、渲染帧、录音、幕后教程、应用包和本地配置不随仓库分发。
