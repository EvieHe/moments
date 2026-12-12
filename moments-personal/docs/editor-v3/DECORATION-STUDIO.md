# DS-20261213 Decoration Studio r1 — 待评审（禁止提前接入运行时）

审计快照：e64c9d666059c31db559523f3b487bfc2a33ecac，PR #9 integration/ios-v1。M04 r3 二次补充优先。本批仅新增设计资产目录及本文；不修改现有编辑器，不改变已批准功能。审批后重新核对 HEAD 与并行改动。历史 ED/MF 兼容要求保留。视觉预览为矢量插画构图，不是真机截图或真实用户照片；需补实拍素材验收。

## 调研、现状和取舍

源码：VectorKitResources/asset-manifest.json 187 条（editorial 116、food-weekly 36、photo-layout 10、shared 25），另有 headphones 补充，188 个 SVG imageset。冻结旧 187 项契约，禁止重命名旧 ID。VectorKitBundle.isSupported 仅开放已支持 vector/text-style 与字段完全匹配的 native component；字段声明不等同于可编辑。VectorKitLibrary 已有搜索、收藏、最近使用（48/256）、分类、类型过滤；默认 native，标签依赖少数名称/ID，插入即关面板，recent 先于保存。PersonalRoot:5133 使用 addDecoration；动画入口额外创建同一种 star。EditorV3Inspector:355–388、578–653 已有颜色、文字/日期、弯曲、填充、透明度、描边、尺寸与三种动效；属性开放分散于条件判断。PersonalStore:194–213、2001–2018 负责比例及单次写入，允许装饰重叠并约束纸边。PaperObjectEditor:410–511 统一画面，native path 与 kit artwork 分支；矢量用 asset image/tint，缺失显示警告，不能直接提供真正描边。PersonalRoot:5620 起已有排除锁定的多选及图层 strip，装饰缩略图是通用图标，待补按能力批量属性。JournalDecorationMotion 已有 Sparkle/Pulse/Float、速度、暂停、Reduce Motion；不另造动画引擎。历史 editor-v2 PRODUCT 共同操作、MF-20261210-01 N05/N07/N08 与 M04-02/03/04/06/07 是约束。尚未穷尽全部历史 ED/MF 或并行未提交代码，接入前补完整差异审计。

调研来源（网页公开证据，非实机操作）：
- Zinnia https://apps.apple.com/us/app/planner-journal-zinnia/id1485310935 与 https://support.pixiteapps.com/hc/en-us/articles/32297292994067-Create-Stickers-in-Zinnia ：主题集合、胶带/卡片/框与收藏，借鉴成套搭配及纸上编辑，不引入订阅商城或独立 Studio 全屏。
- Goodnotes https://support.goodnotes.com/hc/en-us/articles/7353727577359-Create-Use-and-Share-Elements 与 https://support.goodnotes.com/hc/en-us/articles/13682253498767-Improved-User-Interface ：可复用元素、区分等比缩放与内容重排；保留现有 Moments 选择和手势，不搬用套索作为必经入口。
- Canva https://www.canva.com/design-school/resources/using-and-editing-elements/ 与 https://www.canva.com/help/layer-group-align/ 、https://www.canva.com/help/lock-and-unlock-elements/ ：根据素材能力显示属性、位置及层级操作。Moments 默认只显示常用项，不引入永久组。
- 美图 https://www.meituxiuxiu.com/zh-Hans/academy/stickers ：同主题专辑帮助一致性，借鉴主题筛选，拒绝海量同质化图案。
- 黄油 https://bybutter.com/ ：可编辑花字、场景模板；借鉴默认即好看与改文字，禁止复制花字、IP、授权字体。
- Shuffles https://help.pinterest.com/en/article/shuffles 、https://apps.apple.com/us/app/shuffles-by-pinterest/id1573869498 ：取贴、层叠、动效和收藏。保留本地优先，不接外部图源或社交。
- Pinterest https://create.pinterest.com/en-us/creators/trends/ ：手作、纸本记录与灵感板方向；仅用于探索。真实旅行手帐 https://www.acherryontop.com/blog/how-to-junk-journal-using-travel-photos-61706/ ：照片叠纸、胶带作为固定、印章做地点时间、笔迹串联回忆；https://www.acherryontop.com/blog/stash-busting-in-a-travelers-notebook-59316/ ：格纸锚定无照片页。黄油公开示例 https://www.sina.cn/media/3272061457 ：同色拼贴及压花器。小红书公开笔记未取得可核实的原始案例，不冒称完成该平台调研；后续用公开可访问原笔记补充。上述网站均非素材授权来源。

## 一、功能点（纵向）

DS01 分类和资产：一级按用途而非文件类型：笔迹/标记（连接、强调）、纸片（打底、写注释）、胶带（固定、叠层）、边框（构图、取景辅助，独立装饰不裁照片）、标签印章（日期地点编号）、插画（陪衬）、排版组件（文字/清单/日历）、氛围及动态（节奏、情绪）。二级场景标签 daily/food/travel/outfit/pet/reading/collection/mood/calendar/anniversary；主题系列为 Quiet Paper（首批）、以后可加 Moss Walk/Coastal Air 等。默认墨灰 #51483F、苔绿 #75806D、暖玫瑰 #AA8078、麦金 #BC9B69、雾蓝 #819BA0、纸米 #E8DCC7；同页建议至多两主色，装饰不抢媒体、留白建议约 30–45%，非强制。线条圆端、局部不规则，纸片轻微纹理，不使用拟真重阴影或荧光大面积色。首批 32 个不同几何或用途的原创样例，非换色计数。旧素材按稳定 ID 映射新分类（未知归 Legacy），不改旧外观或 favorite ID。每项声明来源、默认值、能力、viewBox、版本、缩略图。资产 [清单](../../design-assets/decoration-studio-r1/manifest.json) / [图集](../../design-assets/decoration-studio-r1/catalog.svg) / [场景](../../design-assets/decoration-studio-r1/README.md)。生产前核对权益与字体，SVG 禁脚本、外链、外部字体、任意 XML 实体。

DS02 浏览与添加：M04 素材→装饰复用 VectorKitLibrary 与 EditorV3Panel，无第二入口；推荐/最近/收藏，默认推荐与八类横滑 chips，搜索中英文名称及场景 tag（不区分大小写、空格词 AND），筛选记忆本会话。空态可清筛选/搜全库，错误显示可重试并保留旧库。点选立即添加一次并选中，默认留在面板以支持连续添加；「完成」收起，纸面单选仍可直接拖动。点击缩略图不弹二级确认；长按预览/收藏，明确「替换」才进入过滤候选；取消不变。recent 仅成功保存后更新；收藏不写作品；单个添加失败不创建空页或误改历史。默认中心附近低重叠放置，连续添加依次错位，保留刻意重叠自由；边界夹取，不重排旧对象。44pt 可触控，纸面锚点稳定，遮挡选区最小平移后恢复。单页模板的装饰开关仍属于模板。

DS03 能力矩阵：所有实例移动、等比缩放、旋转、透明度、复制、删除、锁、图层顺序、撤销；翻转仅非文字、日期、方向性标记和可安全镜像的几何/图形（X/Y），不镜像文字或日期。缩放与宽高调整分离，矢量默认等比；可重排的组件只改尺寸和可用区域。字段映射如下（除明确声明外不开放）：

| 类型 | 额外单项属性 | 批量同语义属性 | 渲染 |
|---|---|---|---|
| 笔迹 | ink、stroke 0.5–12、dash、spacing 0.5–3、bend -1…1、长度 | 同语义 ink/stroke/dash/spacing；bend 同类 | SwiftUI Path / CoreGraphics |
| 纸片/胶带 | fill、纹理、宽高、图案间距、透明度 | fill、opacity；同图案 spacing/texture | 参数化 Path + 有界纹理 tile |
| 边框 | 线色、宽度、圆角、间距、宽高 | ink/stroke，按边框族支持尺寸 | Path；不改变照片裁切 |
| 标签印章 | 前景、底色、文字/日期/编号、字体、边距 | 前景/底色；文字日期仅明确选择同 schema 且显示覆盖预览 | 既有 KitComponentArt + 字体目录 |
| 手绘插画 | 单色 tint（原色多色禁止伪 recolor）、等比缩放、允许的翻转 | 同色语义 tint | 原始 SVG / asset catalog |
| 排版组件 | text/items/date/number/spacing/宽高、字体 | ink/spacing；文本内容仅显式同 schema | KitComponentArt / 原生文本 |
| 氛围及动态 | 透明度、支持时 tint/渐变 stops，effect/speed/pause | 同 motion recipe schema、色槽 | 复用 JournalAnimatedDecoration，静态导出固定相位 |
| 静态位图（后续） | 透明度、等比缩放、合法翻转，不提供描边或改色 | 通用 | 有界解码缓存；首批无位图 |

渐变只给 halo 的显式参数化版本，静态 SVG 原型不宣称可编辑渐变；未接入前不显示。纹理、图案间距、字体、motion 同理：声明是审批后的实现契约，必须以实际 render 输出测试通过才开放。属性语义 key 区分 ink/fill/tint，统一色可映射单色矢量 tint 与笔迹 ink，仅在同色语义。颜色用现有色盘+自定义，恢复默认只恢复当前属性。日期默认页面日期（自定义页沿用现有策略），不自动改历史。字体采用已获授权目录，不内置新字体。

DS04 批量：复用 paperMultiSelection/Order 与现有对象条，选中图形使用真实缩略图；多选可在当前选择中继续添加/移除、同类别全选、全选装饰。锁定不进入可编辑集合；图层可查锁并单独解锁。混选默认能力交集，通用变换可见；只有主动点「仅修改适用项」才显示并集，标明确切 N/M，预览其他不动。不同值显示混合态而非任意第一值。一个 slider 从 gesture baseline 计算、一次松手提交；颜色即时提交一次；选中全套统一风格或批量替换走显式应用草稿，取消零写入。对齐使用旋转后的包围盒，分布至少三项，稳定层级与选择顺序，锁定和未选对象不变，不触发 Cluster/换槽。无法保持纸边时整次拒绝并恢复，禁止部分写入。替换仅目标对象 ID/位置/角度/层级/归属保留，兼容属性逐项传递，不适用采用新默认；预览新比例及边界，确认后单事务。复制新 ID、保留归属规则（模板层复制为手工层）；删除可撤销。解锁单独执行，普通编辑不绕过锁。

DS05 技术：保留 JournalDecoration 与 PersonalLayer 现有字段；新增可选 versioned recipe/assetRef/typed properties，未知字段保留兼容，旧实例不重写。扩展 VectorKitBundle 的 supplemental catalog（独立 namespace，冻结旧 count）；新增 DecorationCapabilityResolver（按 renderer adapter + manifest + instance resolve，默认 deny）；共用 Inspector property descriptor（semanticKey、range、scope、read、validate、patch），不按 ID 写 UI。新增纯函数 batch planner：输入 baseline page revision、IDs、typed patch，输出 candidate page 或错误；预览用同一 renderer，提交到 PersonalStore 的同一 page write/undo 路径；过期 revision/锁定变化拒绝、重新预览，不覆盖其他改动。资源分层：static bitmap、vector、parameterized、motion recipe；矢量 SVG 适合 asset catalog，动态参数用 native Path/KitComponentArt，不能靠重着色位图假冒描边。渲染/导出/缩略图走 JournalDecorationArt/现有 PaperObjectArt，资源缺失的旧层保存原 ID、参数、fallback（可安全占位），不自动删，不能让新插入非法 asset ID。已保存作品与备份校验区分历史缺失容错和新资产严格验证，恢复可重连。模板实例标来源，替换模板仅替换模板管理层；手工装饰与 M04 未上纸资源保持。分享模板过滤私人媒体，不引入任意远程资源。保留静态导出的确定相位，动态导出使用同一确定时钟/recipe，编辑默认静帧，主动重播不写历史；Reduce Motion 仅降级显示，保存配方不变。

DS06 性能、验证：建议首批增量打包 <2 MB（实测再定），缩略图按 viewport lazy load、内存 cache 有上限（建议 16 MB）、内存警告清理，可用现有 loader；纹理 tile 限尺寸；动态可见对象才播放且用既有时钟，不建立每资产 timer，编辑默认静帧。20/50/100 对象页滚动、缩放、切工具、连续添加和后台回前台需实机测，目标交互 60fps、低内存无崩溃；不以浏览器 SVG 预览代替 iOS。导出 PNG/PDF/动态一致性、透明 alpha、200% 放大、大小/裁剪边缘及字体核对。脚本对资源 ID、路径、XML、缩略图、重复 hash、来源做校验，未来加 viewBox/range/渲染样张与发布 bundle size。审批后接入前检查原始 CI 及并行变更；必要自检→分模块提交→同源精确 CI 与个人 TestFlight 并行；P0 启动/数据风险阻止坏包，全量绿后按 runbook 处理。当前不触发新功能包。

## 二、用户路径（端到端）

| ID | 路径 / 可观察验收 | 异常 |
|---|---|---|
| DS01 | 装饰按 8 类浏览；场景检索找到组合；旧作品打开像素对照；旧收藏 ID 可取 | 缺失/损坏资源不崩、不删对象、可恢复 |
| DS02 | 自由页/模板页→素材→装饰→搜中英→连加 3 个→收藏→重开→最近顺序正确；模板填充路径不变 | 搜索空态、取消替换零写入、保存失败不更新 recent；关闭不重排 |
| DS03 | 笔迹调粗细/虚实/弯曲；胶带调长宽/透明；日期戳改日期；多色插画无伪色槽；同一张纸面保持锚点 | 不合法参数拒绝；取消手势还原；滑杆一次撤销；重启/备份仍精确 |
| DS04 | 选择三个装饰和一张照片→交集→仅适用项→颜色/透明度→对齐分布→撤销→锁定对象未改；同类替换保留 ID | 选择变化、并行页面变动、保存失败、越界均不部分提交；取消草稿原页一致 |
| DS05 | 手工装饰+模板格线→试模板→取消→应用→重开/备份/恢复→PNG/PDF/动态导出；删除格线不重生 | 旧模板渲染一次，资源缺失回退，恢复后可重连；M04 双指手势与普通媒体独立 |
| DS06 | 小屏、低内存、100 层、连续操作、动态暂停/重播、Reduce Motion、后台恢复、分享模板 | 记录真机/CI 精确 SHA，不能用静态检查关闭真实用例 |

## 三、产品统一性（横向）

DS01/02：唯一素材入口，原库查询和收藏存储迁移兼容，主题是筛选非新媒体类型。DS03/04：单选、多选共用 resolver、descriptor、即时属性与草稿提交；M04 不增加永久布局组；双指仍操作画布，晚到第二指取消未提交单指。手工装饰普通拖动只移动目标，格线沿用可见线命中，上层媒体优先；新细线/空框用路径命中，填充可命中内部，不以空白矩形吞点击；透明矢量 alpha 近似命中需有界缓存，图层列表可选。DS05：编辑、阅读、缩略图、导出共用状态和渲染；模板往返、页级默认样式不误改装饰；历史事务只新增一个撤销项；锁层不参与。DS06：系统字号、44pt 点击、既有主题、无额外浮窗；吸附一次轻触觉反馈，连续拖动不频繁震动，减少动效遵从系统。

## 原型、验收证据与审批

[浏览原型](../../design-assets/decoration-studio-r1/prototype.html) 展示添加、选区、透明度、对齐与撤销（浏览器预览，非 iOS；完整交互以本文为准）。[编辑前后](../../design-assets/decoration-studio-r1/edit-comparison.svg) 展示单线颜色/粗细/曲率与批量统一颜色/对齐/间距的视觉示意。八个 3:4 页面由同批 SVG 构图：日常、旅行、穿搭、宠物、阅读、日历/情绪、美食、纪念日；收藏可用旅行/图注/票根组合，真实照片场景与原生截图仍待补。素材初稿与设计交付并不等于功能已开发。三维自审：DS01–06 均有三维映射，原请求六大章节均覆盖设计条目；小红书原始案例、完整历史审计、实拍搭配与视觉审核未完成，不能称为全量验收。后续顺序：资产审核/分类映射→resolver+renderer→共用 Inspector/transaction→浏览与批量替换→回归及 TestFlight。需要负责人审批 R1 范围、视觉系列及混选默认交集/显式部分应用方案；批准前保持 review-only。

## R2 补充审计（待评审；不启动运行时代码）

审计基线 bb3885f2050b2e088642b06b19ba08c4c976cc03。实际回读 main:MF-20261211-03、MF-20261212-REPAIR-HANDOFF 及集成分支 MASTER-ACCEPTANCE、V3 ACCEPTANCE、V31、M04、UNIFIED-INTERACTION。V31-07/F04/F18/A08/A09/A14 是原生装饰既有验收；F05/F18/F29 与 M04-02/03/04/06/07 约束入口、叠放、播放、格线及事务；交接 I03/A01/A02/O02/K03 属共享风险，不能重复修复或关闭其他 Agent 的验收。ED09 对应 M04 装饰命中与历史兼容，原始 ED 详细独立文件未定位，继续沿 M04/MASTER 映射而不宣称已穷尽。

补充真实案例：Zinnia [1.44 Studio](https://support.pixiteapps.com/hc/en-us/articles/48375608462099-Zinnia-1-44) 支持编辑中浏览及扩展聚焦素材；Canva [元素颜色](https://www.canva.com/help/element-color/) 明确无色槽即不可改色；[图层管理](https://www.canva.com/en_in/help/finding-and-arranging-layers/) 为重叠对象提供直接定位；[日本旅行数字手帐](https://note.com/wandereryuko/n/ne12a9adf463a?hl=en) 重复使用统一风格和版式以减少空白页决策负担；[真实旅行手帐示例](https://www.lemon8-app.com/%40maddycramos/7232061906050105862?region=us) 以地图、门票、名片等真实纪念物为主，胶带和手绘仅引导。小红书公开原笔记仍无可核实结果，不当作已调研。上述图像仅参考，不进入资产。

- [完整八场景图集](../../design-assets/decoration-studio-r1/scene-gallery.svg) 从远端八张实际 SVG 组合，不是外部图或原生截图。
- [属性契约](../../design-assets/decoration-studio-r1/property-contract.json)：32 项逐资产类型、适用属性、默认值、几何规则。旧素材的 editableFields 是声明而非事实；有效能力取适配器支持与声明交集。旧字形 artwork 不变成可编辑文本。宽度/高度纸面逻辑 pt；线宽、图案间距等从素材设计坐标适配一次，改变长度时不偷偷改变线宽。dash gap、pattern pitch、calendar pitch、文字行距、齿孔 pitch 不跨语义批量修改。日期默认插入时解析并持久化；示例日期不硬编码为真实作品日期。方向性及文字组件不翻转。锁定或不适用项不改；混选适用项选择明确 N/M。页面默认仅作用其声明的媒体/样式语义；不把装饰 fill/ink 默认为照片颜色。
- [旧库路由](../../design-assets/decoration-studio-r1/legacy-routing.json)：187+1 项保留 ID 和外观，设计分类仅作索引，原 photo-layout 不混入装饰。旧 UI 文案资源留 Legacy，不推荐为日常装饰；未经原生核实的组件不开放新属性。分类可在评审修订，不做存储迁移。
- [回归矩阵](../../design-assets/decoration-studio-r1/acceptance.json)：14 条可观察用例，全部 NOT_RUN，审批后转入当前验收台账，保留现有用例。静态检查或素材路径存在不等于软件通过。

新增范围仍待明确批准。R2 当前限制：八场景为插画构图研究，真实照片作为视觉主角的对照未交付；未完成全资产逐文件 XML 解析和本地渲染检查；视觉及交互方案未完成真机验证。当前不声明生产级设计完成。

## R3 · 已授权素材入库与编辑器集成（2026-12-13）

负责人已明确授权先素材处理、再交互设计、再原地实现，不另开功能分支。视觉口径：INS 无外部阴影的生活小物、韩系玻璃果冻、美式简笔画、认可的纸质/胶带/文字样稿；去掉不适合商业内置的品牌字样和低质量切片，不将用户参考截图入库。R1 32 个代码手绘样稿视觉未通过，不入生产目录；R2 属性契约中的未实现项目不能宣称可用。R3 审计基线 6f409fc87f46308a2613af53bc9155700ca7f1c4，复用 M04-03/04/05/06/07、V31-07、ED09、MF F18/F29 及 MASTER。

### 一、功能点（纵向）
- DS01 资产：生成原图留审查证据，按连通域/手工框分割、透明度清理、去相邻碎片、验证像素与深浅底预览；不压平透明玻璃为不透明矩形。AI 生成的独立生活小物/纸片/水彩用 PNG，黑色简笔画可从真实生成图描摹 SVG（像素轮廓对照后才准入）；文字内容和数字组件由现有原生 KitComponent 实现。未经审核的混合板、蒙版形状暂不入库；剪裁仍沿用照片 Shape，不把图形贴纸冒充照片蒙版。新资产采用 ds2- 稳定 ID、源图标识、分类、中文/英文搜索词、尺寸、SHA256；已有 187+1 素材、历史 ID/外观不变。新素材采用补充 JSON manifest + 原 Xcode asset catalog；不修改旧 schema/老模板，原生加载只接受实际存在的图片。缺失或非法清单不影响启动与旧作品。
- DS02 入口：现有「素材→装饰」，新增系列筛选 INS/Glass/Ink/Paper/Tape/Watercolor/Lettering 等，首屏推荐新素材，原 Shapes/Recent/Favorites/Calendar/Frames/Editorial 仍可访问；中英文多词搜索，不引入新页面。每个卡片真实预览与收藏；普通添加成功后选中并沿现有行为收起面板，重新打开保留分类与筛选（如状态生命周期允许）。最近只在成功插入后记，失败不误记。连续添加若保持面板涉及当前 M04 书签状态切换，先不改变既有单击关闭语义；可用原多选和重开入口，后续验证才扩展。保留 native 预设和动效入口。
- DS03 单选：所有装饰沿既有图层位置/变换、等比缩放、透明度、复制、删除、锁、层级、撤销；黑色原生矢量仅真实单色支持着色。多色及拟真 PNG 不暴露伪改色/描边；动态属性使用已有 decorationMotion；不能把照片效果/贴纸描边直接施加在不兼容图形上。文本、日期、播放器使用已经存在且实际支持的 KitComponentSpec 字段。新增图形不改变现有照片/文字/格线。
- DS04 多选：沿现有 paperMultiSelection、Arrange 及 atomic applyAutoLayout；装饰在多选条显示真实 artwork；入口与贴纸一致；锁定不参与，允许临时选择全体或仅装饰，原多选退出恢复单选。色彩及透明度等批量变更必须通过共享样式草稿/原子事务且实际支持才开放；不创建第二套保存历史，不将颜色字段等同。格线遵从 M04 独立命中/模板生命周期，不加入新素材默认分类；布局仍只作用兼容媒体。
- DS05 渲染存储：新静态图片通过现有 kitVector 与 JournalDecorationArt 原图分支，单色 tracing 使用现有 tint 字段；PNG 使用原比例、无外边框，不新增引用到 StickerStore。编辑/阅读/缩略图/导出共享既有 render 路径；测试历史备份、模板导入、缺失资源。新资源只本地打包，不引入网络下载或第三方生成服务。
- DS06 验收：资产逐项 SHA、透明通道、重复 ID、编译 asset catalog；设备观察首屏、纸面缩放/遮挡、连续添加、锁、撤销、模板往返、静态/视频导出及旧数据；本地 asset 检查不冒充原生回归。

### 二、用户路径（端到端）
DS01/02 自由页/模板页 → 素材→装饰→按系列浏览/中英文搜→点选→纸面选中→操作→收藏/最近重开，添加失败不产生最近、幽灵层或空作品。DS03 单色线稿着色、多色原图只透明度/尺寸，操作松手一次撤销；保存重开保持。DS04 已选装饰→Select→纸面/图层条多选→Select decorations→现有 Arrange；锁定不动、退出保留原对象独立编辑。DS05 月历删格线/切换模板保留手工装饰，恢复备份同 ID，分享和导出不出现控制层。DS06 检查不同纸色与缩放、资源缺失安全退化及 native CI/TestFlight。任何未验证功能单独标 I/N/BLOCKED。

### 三、产品统一性（横向）
沿 M04 的单面板、固定纸面、既有 Inspector / JournalDecoration / PersonalStore / history / renderer，使用现有 .kitVector 存储和 stable asset ID，不新增对象类型或导入模式。原向量合同不变；补充库按独立 namespace 加载，只注册实存图片；新素材类别/推荐不影响旧 ID 收藏和模板。多选同一选择集合、操作顺序与原子排版；不在普通装饰操作触发自动布局。设计取舍：照片异形蒙版与 UI 组件既有能力优先，不以 AI 生成文字的位图冒充可编辑组件。用户授权的是这些素材及自然集成，未授权推翻 M04 编辑器。

### R3 交付状态
设计先提交；所有资产处理、源码实现、远端二进制上传、native CI、TestFlight 和真机证据分别记账。不能把本地 ZIP 或示例目录当成已在 App 中可用。原始生成图中带品牌的候选不纳入生产包；商业发行仍需权利核对。 

### R3 资产与代码交付检查点

素材冻结 `3c503e6bd651a260e5574130aaae64b504986863`：142 个独立 RGBA PNG（INS 18、Glass 25、Ink 19、Paper 20、Washi 20、Watercolor 21、Lettering 19），7,507,857 bytes，远端目录和清单 ID 一一对应，每个上传 blob 哈希与本地相同。原 187+1 资源未改；此前未认可的 32 个 SVG 不接入。25 个额外彩色卡通候选保留评审，不强制混入用户已认可的黑白简笔画。19 个线稿 SVG 描摹候选不替换 PNG 原稿，16 个确认为单色的线稿可用原生 tint，3 个有色星月线稿保持原色。数字元素复用原有组件分类；新照片异形蒙版尚未获得独立样板，沿用原裁剪能力。艺术字是固定图形，编辑文本使用现有原生组件。
- DS01：本地 142 个文件尺寸、RGBA、透明像素、SHA256、CRC、唯一 ID、ZIP 完整性检查通过；远端目录 142/142，无缺失。
- DS02：分类与中英文搜索、成功插入再记最近、原有选择/关闭行为已接入；真机未执行。
- DS03：既有等比变换、透明度、动效、原图与单色 tint 共用；不提供假描边；新增资源缺失时拒绝插入。固定艺术字不冒充可编辑文字。
- DS04：既有多选选择范围、真实装饰缩略图、共同能力颜色/描边及批量透明度；未引入第二条保存链。显式跨能力部分应用及保持面板连续添加不在本次实现；设计为后续独立验证项，不能称已完成。
- DS05：共用 .kitVector / JournalDecorationArt / PersonalStore、原有备份版本门禁；新增单测覆盖冷启动、拒绝未知 ID、备份、批量锁定/撤销及静态导出；动态图和模板往返尚未实际执行。
- DS06：本地资源通过；原生编译、单测、UI、真实照片搭配、真机性能及 TestFlight 仍以实际 run 为准，不能用源码存在代替通过。新增 UI 用例 testSupplementalDecorationSearchInsertAndUndo；旧有三个装饰 UI 用例显式滚动分类条，保留原断言。

### R3.1 连续添加与适用项编辑
基线 `a60a2aef7f4c631ad8a2acc19afc762ee8867d02`，沿用 DS02/DS04。普通点击仍关闭面板；显式「连续添加」在同一面板保留搜索与分类，成功落纸后选中最新对象，关闭即退出本次模式；固定纸面九个小偏移位置轮换，不重排旧层，每次独立写入与撤销。只有本次新增对象的选区变化保留素材库，普通选择/切工具仍关闭。装饰批量默认同语义交集；显式「仅修改适用项」按单色 tint、原生图形 ink、组件 foreground、原生描边分别显示 N/M，排除锁定与不支持项，原有 page style draft/事务不变。色彩语义不混同，opacity 仍统一；不新增照片蒙版或装饰对象类型。新增原生 unit / UI 用例，尚未执行，不将源码提交当验收。

自审：连续添加开关并入搜索行（键盘聚焦时隐藏、模式不丢失），不增加固定抽屉控制高度；适用项编辑先计算/验证所有候选再一次写入草稿，避免对回调求值两次。全量 CI 和个人发布使用含此修订的源码。
