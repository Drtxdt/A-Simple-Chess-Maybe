# 0.3.2 验收记录

基线为 8530be0c275d7575a4b87261157b306e0ffcb174。Linux Godot 4.7.2 stable，实际模板与控制台哈希在 tools/build-lock.json。所有测试数据使用独立目录。复建指引见 docs/REBUILD.md。项目以源码生成最终包。交接补丁含原始资源和测试，不含 EXE。

## 源码

- 在独立的最终源码快照运行 tools/verify.py --only，按 qa/verification_groups.json 中 group 的 0 至 3 分组指定测试，各自指定独立的 --output 和 XDG_DATA_HOME。v03_narrative_interruption 由 v03_narrative_flow 自动派生。四组均验证运行期间源码不变，四份指纹逐项一致。qa/verification_source.json 保留其中一份，304 个文件与交付工作树相同。开发中较早的一次综合运行跨越源码修改，不作为最终指纹依据。
- coach/coach_verification.json 取自 tools/coach_verify.py --full --jobs 4，在独立工作副本执行。coach_verification_source.json 内所有哈希与交付核心相符。coverage_v03.csv 逐项记录初次偏离。frozen_256.json 只提取双方走完两次偏离后的切点，保留完整局面和旧动作，避免重新抽样。把 verify_frozen.gd.txt 复制为临时脚本并运行 godot --headless --path . --script tests/verify_frozen.gd -- --qa 可核验 256 个局面与旧版本白方每一步。切点已复演，零错误。新策略版本应分离历史验证和后续白应。
- 见 rook/README.md。coach/rook_before_input.json 和 rook_after_input.json 固定相同的新提示，只比较拾取优先级的影响。这里的前测不是原版 0.3.1。qa/opening_freedom.json 为完整开局棋规测试，含黑后吃车后白方所有回答与实际后续的独立核验。

## 导出包

在锁定模板和引擎路径下运行 python3 -X utf8 tools/build.py --no-zip。qa/build.json 记录引擎、版本、输入和 EXE 指纹。打包器去掉编辑器桥接并设置明确导出模板，故暂存的 project.godot 和 export_presets.cfg 与开发工程不同。qa/package_audit_release.json 来自对同一可执行文件所嵌资源的审计。

在项目目录外以 godot --headless --main-pack <EXE绝对路径> --quit-after 1000000 -- --qa --acceptance --report=<输出路径> 读取 Windows 文件中的资源。qa/embedded032.json 是原始报告。编辑器引擎的 source_or_package 字段为 source，正常流程用的是 EXE 内嵌游戏资源，宿主进程为 Linux 控制台引擎。没有原生 Windows 启动、GPU 性能或实体输入证据。qa_shortened_motion 为真。使用同样的 --main-pack 另加 --script <外部脚本绝对路径> -- --qa 检查 rook_input、ordinary_input_test、ink_set_test。外部副本仅把写报告的 res://tests/output 改为可写的 user://tests/output。三个报告的结构化结果为 qa/pack_*.json。它们使用真实场景、模型和模拟输入。

qa/next_design_probe.json 取自下一章任务书所附的独立三局探针。只用于说明三个残局例子成立。当前游戏没有归还动作。
