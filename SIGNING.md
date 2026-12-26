# 签名与构建说明

## 弹窗 APK 签名

仓库内的预编译 [popup/popup.apk](popup/popup.apk) 使用 Android debug keystore 以 APK Signature Scheme v3 签名：

- 证书 DN：`CN=Android Debug, O=Android, C=US`
- 证书 SHA256：`5d094b5e5f337e7de51ff55a09a4609281e5e3f0fe9613e731bfb8169aea8223`
- 证书 SHA1：`a1804596f3b5ce10855a18ac7e4c6fcbef9793df`
- 证书 MD5：`46474728f21c325a18b3b7b6ace43c7b`
- 公钥 SHA256：`b78e2a6d23aa15d1c5d6314a2df17d96209441c63507ab9742ae1126f0f5e090`
- `popup.apk` SHA256：`89B0AA42AEDC30085671AD1473910C89B55756671426C60E3B58B02A92162846`

**私钥密钥库（debug.keystore）不提交到公开仓库**，避免私钥泄露。`module/app/popup.apk` 与 `module-temp/app/popup.apk` 已包含同一份预编译签名 APK，普通用户直接安装模块 ZIP 不需要重新构建弹窗。

如果修改弹窗源码后需要构建：

```powershell
cd popup
powershell -ExecutionPolicy Bypass -File .\build_popup.ps1
```

脚本在找不到 `debug.keystore` 时会自动生成新的 debug keystore（口令均为 `android`，alias `androiddebugkey`）。注意：新生成的 keystore 与旧设备上的弹窗签名不同，覆盖安装已有 `com.youlong.shieldpopup` 时 Android 会拒绝 `pm install -r`；正式发布请使用自己长期保存的 release keystore，或先卸载旧弹窗再安装新版本。发布者应自行备份正式签名密钥，不要把私钥提交到仓库。

`apksigner verify --print-certs popup/popup.apk` 可检查签名。

## 模块 ZIP

`build_zip.py` 和 `build_temp_zip.py` 使用 Python `zipfile` 直接打包模块结构，不做 APK/JAR 签名；KernelSU / Magisk / APatch 模块安装不要求这种签名。

```powershell
python build_zip.py
python build_temp_zip.py
```

当前发布包已放在 `dist/`：

- `dist/游龙安全护盾-v1.10.11.zip`
  - 588,060 字节
  - SHA256：`E835C4AEAFE4355E69755BDFE0E430B37C812685F9DB7F13F20A91759DFBE42A`
- `dist/游龙安全护盾-临时Root版-v1.10.11-temp.1.zip`
  - 610,372 字节
  - SHA256：`F0DF94CCCFF5B2C78788DA7ECBA30BE4E1C4C1A5652B41C6F7AA04295B0C34C7`

## 许可

仓库原有 `LICENSE` 为 Apache License 2.0；源码与文档按该许可证发布，第三方二进制/工具（Android SDK、KernelSU 管理器 APK 等）不包含在仓库中，需按各自许可证使用。
