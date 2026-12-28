# V5 构建与发布

工作流位于 [build.yml](../.github/workflows/build.yml)。仅在仓库已推送并启用 Actions 后生效。Windows 暂不签名。Android 正式包使用维护者管理的应用签名密钥，独立于 Windows 证书。

| 触发条件 | 构建与校验 | 产物去向 |
| --- | --- | --- |
| 合并请求、推送到 main、手动运行 | Windows x64、Android ARM64 + ARMv7，使用一次性 APK 测试密钥 | Actions → verified-packages，保留 7 天 |
| 推送形如 v5.0.0-alpha.8 的标签 | 校验版本号、发布说明、main 历史、签名指纹、打包和换库 | 校验成功才创建 GitHub Release 草稿 |
| 维护者在 Releases 点击 Publish release | 人工复核后公开 | 带 alpha、beta 或 rc 的标签标记为预发布 |

## 首次部署

1. 在干净仓库设置默认分支 main，开启 Actions，允许工作流使用官方 actions。将默认令牌权限设为只读。仅 draft 任务请求 contents 写权限，不配置个人访问令牌。
2. 设置 main 的合并检查和 `v5.*` 标签保护，仅允许维护者创建发行标签。检查仓库的工作流和脚本改动，避免未审查的代码接触发布密钥。
3. 在 Settings → Environments 创建 `test-build`、`android-release` 和 `github-release`。测试环境保持无密钥。两种 release 环境仅放行匹配 `v5.*` 的标签。按仓库功能设置必要的人工审查，避免维护者无法审核自己的单人项目。
4. 在 android-release 环境添加以下两项 Secrets 和一项 Variables。禁止存入仓库或测试工作流。使用自行保管、已离线备份的 PKCS12 密钥库，别名 `viewer`，密钥和库使用同一口令。普通测试密钥不能用作正式更新密钥。
5. 在 Actions 手动运行一次，检查构建日志和产物。测试版 APK 每次使用新密钥，不能依赖它覆盖更新。应用数据需要保留时使用独立测试设备。
6. 发布前确认作者、素材和第三方授权。核对 Qt 动态库及相关源码和许可分发安排，确认用户导出可执行文件的授权范围。当前讨论稿不生效。

| 名称 | 类型 | 内容 |
| --- | --- | --- |
| MAOMAO_KEYSTORE_B64 | Secret | PKCS12 二进制文件的单行 Base64，不要将它写入日志 |
| MAOMAO_SIGN_PASSWORD | Secret | 签名口令 |
| MAOMAO_SIGNER_SHA256 | Variable | 可信 APK 或证书的 SHA-256 指纹，允许冒号分隔 |

**签名与权限**　构建任务只读。签名步骤在临时路径恢复密钥，签名完成后删除临时密钥，再做验收。校验失败时不会回退测试密钥。上传仅包含指定成品目录。草稿任务不接收签名密钥，不执行下载的程序。

## 发布一次更新

先同步 `src/CMakeLists.txt` 和 `src/android/AndroidManifest.xml` 中的数字版本，在 docs/releases 下添加与标签同名的 Markdown 更新说明。示例如 [v5.0.0-alpha.8](releases/v5.0.0-alpha.8.md)。当前以 v5 为主版本，允许正式版、alpha、beta、rc 及其数字序号。将通过测试的提交合入 main 后，在该提交创建标签并推送。

```powershell
git tag -a v5.0.0-alpha.8 -m "猫猫游戏库 V5 Alpha 8"
git push origin refs/tags/v5.0.0-alpha.8
```

草稿应有六个附件，分别为桌面版 7z、Android APK、Demo.mmcards、LICENSE、THIRD_PARTY_NOTICES.md、SHA256SUMS.txt。示例口令 `demo-500`，不包含真实游戏资料。仅更新个人库时，在管理端导出 .mmcards 即可，无需触发软件发布。

核对草稿标签、附件和测试机表现。测试首装、覆盖更新、冷启动、拖入卡片、从其他应用打开、重新确认声明及分享图片。确认后再手工发布。失败时先看出错步骤，检查同标签草稿是否已部分上传。工作流不覆盖已存在的版本。公开版本修复建议使用新标签。

## 校验下载

将校验清单和下载的文件放在同一目录，使用 PowerShell。可以只下载自己需要的包。核对清单来自可信发布页，文件哈希不提供发行者身份认证。

```powershell
$file = 'ADVICE-Game-Library-Desktop-Windows-x64-v5.0.0-alpha.8.7z'
$actual = (Get-FileHash -Algorithm SHA256 -LiteralPath $file).Hash
if ((Get-Content SHA256SUMS.txt) -notcontains "$actual  $file") { throw '校验失败' }
'校验通过'
```

参考 [GitHub 环境管理](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments) 和 [GitHub CLI 发布命令](https://cli.github.com/manual/gh_release_create)。
