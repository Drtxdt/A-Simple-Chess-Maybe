# 等待最终QA整合：bb46非GPU事实

本文件是待合并材料；不修改或定稿docs/QA.md，不把caa4的GPU和原生记录换名冒充bb46。

- 包：标准EXE `bb46a095f9dce4df0e06cda61973c95e98828358d42c4c3a14354c2e68f3ee4f`，132,887,648B；标准ZIP `cc42a228e0ea36170ce590b41c2e217d11963418ee0e02297f584e1da2eb7c8e`，56,448,345B。候选/标准/ZIP内EXE同字节，未重新export。
- 源码：34测试调用（33脚本）+1 import全PASS，285文件运行中和独立当前核查均未变。数字求和11,252不当作独立case或人类数据。三波纹修复文件差异已列archive_check。
- A/F/E：八课183、主控56、slice27、memory272/原生败谱220、narrative195/真实整场872/中断17、保存149/队列47/交易43/准备33/11次关闭38都在本次默认实际重跑；不是沿用caa4测试日志。
- B/C/D：原14组的11个纯核心SHA全部未变；509仍8终局、296原地、205一次恢复；256严格两错仍6原地、250恢复、133实际磁盘重载，814轨迹独立重放。明确这次是同核心复用而非又一次全枚举。
- H：新reveal默认headless264；精确bb46嵌入包以pinned console + 外部冻结reveal test再次264 PASS、44个actor-wave采样。此为包内路径/actor override合同，最终实际原生连续图与GPU逐图证据仍等待主验收提供。
- I：实际EXE439 PASS；严格425资源审计，23,694,382资源字节；零网络capability AppContainer439 PASS，令牌LowIL/capabilities0，公网直接TCP10013，19项ACL复核无SID残留，临时profile已删。范围是进程能力隔离，不是物理/全机断网。
- 复建：临时源ZIP `d52255305573ff79fd8401c86859e96fbf026accdbf1b8913512666e5352496e`，2018项验证，在中文空格路径新目录用包内工具构建。复建EXE `1430a2ae36aa676c8ca3562a87610b6ee0526f43c2a61e2a1639ff3c3a913345` 的实际439流程PASS。221生产输入同；425成员374同、51只在scene node_ids数组不同；PE前缀同，不宣称EXE字节同。
- 待替换的旧QA内容：开头caa4“候选H未通过”状态、包SHA/体积、指向final_source_release的旧默认链接、caa4独占GPU表及旧截图/原生引用。必须等新bb46 native/display/GPU对应路径再改，不使用旧70.926ms数值冒充新包。
- 不变边界：真人未测；系统100%/125%仍未实测；150%×4实际窗口若新矩阵通过才能指向新包。无音频/无API消费/无远端推送。

发布索引核对已完成，见publication_evidence_check.json；该文件仅检查已有报告和链接，没有运行游戏。
