# Sculta 立式砂磨机 3D 查看器

一个纯本地的 three.js 查看器，加载 `vertical_sand_mill.glb`（由 Sculta + Julia 绑定生成）。
three.js 依赖已全部放在 `vendor/`，**不访问任何 CDN**。

## 目录结构

```
sculta-viewer/
├── viewer.html                 查看器页面（importmap 指向 ./vendor/）
├── vendor/                     three.js r160 本地副本
│   ├── three.module.js
│   └── jsm/{controls,loaders,utils,environments}/...
├── vertical_sand_mill.glb      3D 模型（21 个零件，glTF 2.0）
└── README.md
```

## 运行

解压后在本目录（`sculta-viewer/`）启动一个静态服务器：

```bash
cd sculta-viewer
python3 -m http.server 8000
```

然后浏览器打开：<http://localhost:8000/viewer.html>

> 不要直接双击 `viewer.html`（`file://` 打开）：页面用的是 ES module + importmap，
> 浏览器会因 CORS/模块加载策略拦截而白屏，必须通过 http 访问。

端口被占用时换一个即可，例如 `python3 -m http.server 8080`，地址相应改为
`http://localhost:8080/viewer.html`。

## 操作

- 左键拖动：旋转
- 滚轮：缩放
- 右键拖动：平移

## 自定义

想换成自己的模型，把 GLB 放到本目录，并修改 `viewer.html` 中 `GLTFLoader().load('./vertical_sand_mill.glb', ...)`
这一行的文件名即可。
