# 霓驰 NEON DRIFT

[打开桌面键鼠试玩](https://ct-yx.github.io/neon-drift/)

原始工程由盒子姬公开分享。这个仓库提供网页版试玩包和部署流程。[署名与许可](https://ct-yx.github.io/neon-drift/credits/)

## 发布

将 Web 导出内容压缩为 `neon-drift-web.zip`，作为 Release 附件上传。运行「发布试玩版」工作流时填写对应的 Release 标签。ZIP 根目录包含 `index.html` 和其他 Web 导出文件。

也可上传分卷 `neon-drift-web.zip.part-*` 和校验文件 `neon-drift-web.zip.sha256`。工作流按文件名顺序拼接分卷，并验证合并后的 ZIP。
