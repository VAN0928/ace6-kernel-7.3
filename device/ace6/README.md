# Ace 6 原厂模块清单

从本机 ColorOS 17 的原厂分区备份整理而来：

| 文件 | 内容 |
| --- | --- |
| `boot.load` | vendor_boot 第一阶段 `modules.load`（149 条） |
| `recovery.load` | `modules.load.recovery`（510 条） |
| `blocklist.txt` | `modules.blocklist`（63 条） |
| `vendor_ramdisk_modules.txt` | 第一阶段 ramdisk 内 519 个 `.ko` 文件名 |
| `system_dlkm.load` | system_dlkm 加载列表（78 条） |
| `vendor_dlkm.load` | vendor_dlkm 加载列表（635 条） |
