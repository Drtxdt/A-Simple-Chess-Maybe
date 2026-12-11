# Windows 导出包的无网络能力验收

2026-12-11，Windows x64，Godot 4.7.2。结论：**精确导出 EXE 在零 capability 的 Windows AppContainer 内完成真实 headless 全流程，439 checks、0 failures、退出码0**。运行没有改动全机防火墙、网络适配器、代理或 loopback exemption，也没有读取 `.env` 或用户现有游戏存档。

最终文件 SHA-256：`bb46a095f9dce4df0e06cda61973c95e98828358d42c4c3a14354c2e68f3ee4f`。测试源文件为 M5WaveFixed 候选；已同字节复制到 `builds/A-Simple-Chess-Maybe-0.3.0-Windows/A-Simple-Chess-Maybe.exe`，候选、标准 EXE 和标准 ZIP 内的 EXE 三者 SHA 一致，见[提升记录](../final_rebuild/promotion.json)。隔离测试的源 EXE、测试前副本、测试后副本也一致。测试直接启动这个 EXE 的主场景内置入口，未用 console engine 替代游戏：

```text
A-Simple-Chess-Maybe.exe --headless --log-file <isolated game.log> -- --qa --acceptance --report=<isolated acceptance.json>
```

## 可复查证据

- [启动、实际令牌、联网探针与清理](20261211_113334_6b715b/launcher.json)
- [实际游戏439项完整报告](20261211_113334_6b715b/acceptance.json)
- [游戏stdout日志](20261211_113334_6b715b/game.log)
- [清理后的19项目录/文件ACL复核](20261211_113334_6b715b/cleanup_audit.json)
- [实际嵌入资源包审计](package_audit_wave_fixed.json)：425个文件，23,694,382字节，0 failures。新增检查明确禁止 `_user`、`editor_settings`、`editor_doc_cache`、`.editor` 与编辑器缓存目录。
- [检查入口与证据SHA](verification.json)，[本轮启动器源码](20261211_113334_6b715b/harness_source/)。

创建容器的启动器是普通用户 Medium IL，非管理员。它调用 `CreateAppContainerProfile`，为唯一临时SID创建profile，再通过 `SECURITY_CAPABILITIES`（空数组、数量0）和 `CreateProcessW` 启动。游戏在恢复主线程之前已经核实：`TokenIsAppContainer=1`、`TokenCapabilities=0`、SID与新profile一致、完整性级别为Low。这遵循微软的 [AppContainer启动流程](https://learn.microsoft.com/en-us/windows/win32/secauthz/implementing-an-appcontainer)；[令牌字段定义](https://learn.microsoft.com/en-us/windows/win32/api/winnt/ne-winnt-token_information_class)提供了独立的实际进程验证入口。

同一容器的自检helper还从内部读取自身令牌，与启动器读到的结果一致。直接公网TCP `1.1.1.1:443` 得到明确的 `WSAEACCES=10013`，计时粒度内为0ms。普通进程能连上临时loopback监听器；容器内连接超时，监听端没有收到该连接。超时和明确拒绝分别记录，没有把两者混称。普通进程对公网地址也超时，因此公网证据依赖的是容器内明确的系统授权拒绝，未将“该地址一定在线”作为前提。

容器内实际游戏用45.925秒完成三级提示、试摆丢车、明确局部恢复、首胜裁决、对手继续、记忆重玩、两次完整84 ply败局、借据取消/确认、死神解局和四个练习。报告是`scope=full_runtime`、`source_or_package=export`、`debug_bridge=false`。本次没有GPU截图，原生输入和GPU验收另行记录。

## 隔离和清理边界

只给本次新SID授予测试`bin`目录读取/执行、测试`data`目录修改权限。子进程环境使用显式最小列表，APPDATA、LOCALAPPDATA、TEMP、USERPROFILE均指向测试目录，不继承API密钥。容器自身由Windows创建的临时profile在结束后调用 [DeleteAppContainerProfile](https://learn.microsoft.com/en-us/windows/win32/api/userenv/nf-userenv-deleteappcontainerprofile) 删除，返回0，profile路径已不存在。

测试目录已移除临时SID的全部访问条目；19项检查未发现残留ACE。原DACL的访问条目逐字节一致。Windows在恢复后增加了`D:AI`自动继承标识，因此原始SDDL字符串比较为false，原因和二进制ACE相等结果一起保留，没有声称所有安全描述符字节完全不变。

范围是**该测试进程的零网络capability隔离及直接socket实证**。这不是物理拔网或全机断网，也没有测试由系统代理/服务代为发出的网络请求。微软说明没有网络capability的AppContainer不能直接访问网络；此处同时保留真实令牌和运行结果，而不只依据配置推断。

## 复跑与原始探索记录

在普通用户PowerShell运行 `tools/test_offline_appcontainer.ps1`。默认检查标准 EXE 与相邻 `build.json` 的 SHA；也可同时指定 `-Executable <项目builds内EXE> -ExpectedSha256 <64位SHA>`。它用系统.NET Framework编译 `tools/offline_appcontainer.cs`，每次创建唯一临时profile和测试目录，并在finally恢复权限、删除profile。编译器和测试启动器不进入导出包。不需要管理员或UAC自动操作；Codex工具自己的父AppContainer不能创建这类profile，所以本轮通过正常工具审批在普通用户上下文执行。

保留两次探索失败：`20261211_100846_1560c5`是工具父容器内创建profile遭Windows `E_INVALIDARG`；`20261211_100921_304ede`已成功隔离，但启动器最初把loopback超时强行转为数字，发生FormatException。后者的profile和ACL同样已清理。这是启动器缺陷，不是游戏失败，也不是自动审批拒绝。

资源包审计使用锁定Godot console engine的 `--headless --main-pack <EXE> --script res://scripts/qa/package_audit.gd`；该步骤仅检查EXE嵌入资源。工作目录必须是导出目录：从源项目目录运行时，Godot的`FileAccess.file_exists`会探到源项目addon，产生假阳性；该无效试运行保留为`package_audit_sourcecwd_invalid.*`。`tools/verify.py`已使用导出目录作为cwd。普通玩法验收仍始终启动精确导出的EXE。

`20261211_101128_6931a2`、`verification_preclean.json` 和 `package_audit.json` 保留旧 `f0b1d445…` 包的原始记录：它的439项隔离流程确实通过，随后干净源码复建发现其误含三份编辑器缓存。因此它不是最终包。工具已把构建用户目录移出 STAGE，补充包审计，重建后再次跑本页的全部439项。旧 EXE 和 ZIP 原件保存在[首次提升记录](../final_rebuild/promotion_pre_memory_fix.json)所列的 `previous_exports` 目录。

`20261211_102935_5eef07`、`README_pre_memory_fix.md`、`verification_pre_memory_fix.json` 和 `package_audit_clean.*` 保留 fe8f957a… 清理包装后的439项成功记录。随后原生第三盘发现记忆选择优先级边界，修复后本页已经对 caa4fe21… 重新完整验证。各轮记录分别标识，没有把旧流程冒充新包结果。

`20261211_104853_367bc2`、`README_pre_wave_fix.md`、`verification_pre_wave_fix.json` 与 `package_audit_memory_fixed.*` 保留caa4记忆修复候选的离线结果。之后原生连续演出发现人物材质回跳，本页已对修复后的bb46包重新运行全部439项，并检查同一新SID清理。离线通过不代替视觉复验。
