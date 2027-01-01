// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/app_identity.dart';
import 'package:flutter_nc_deck/src/i18n/deck_strings.dart';

/// 中文文案。
class ZhStrings extends DeckStrings {
  const ZhStrings();

  @override
  String get cancel => '取消';
  @override
  String get save => '保存';
  @override
  String get delete => '删除';
  @override
  String get archive => '归档';
  @override
  String get edit => '编辑';
  @override
  String get retry => '重试';
  @override
  String get refresh => '刷新';
  @override
  String get none => '无';
  @override
  String get untitled => '（无标题）';
  @override
  String get cardMenu => '卡片操作';
  @override
  String get openInWeb => '在网页中打开';

  @override
  String get loginTitle => '连接你的 Nextcloud';
  @override
  String get loginSubtitle => '登录一次就行。之后看板、卡片、评论都在这个客户端里，和网页端、手机端保持同步。';
  @override
  String get loginServerHint => 'https://cloud.example.com';
  @override
  String get loginUserHint => '用户名（Nextcloud 登录名）';
  @override
  String get loginInBrowser => '在浏览器中登录';
  @override
  String get loginManualToggle => '已经有应用密码？手动填写';
  @override
  String get loginWaitingAuth => '在浏览器里点「授权」，授权完成后这个窗口会自动跳到看板。浏览器没弹出来就点「重新打开」。';
  @override
  String get loginBrowserNote => '密码在 Nextcloud 网站里输入，客户端只保存服务器下发的应用密码。';
  @override
  String get loginFooterNote => '还没填服务器地址？在最上面的输入框里填。';

  @override
  String get boards => '看板';
  @override
  String get boardsEmpty => '还没有看板';
  @override
  String get boardsEmptyHint => '点右上角 + 建一个，或去网页里创建。';
  @override
  String get newBoard => '新建看板';
  @override
  String get newBoardHint => '新看板名称，回车创建';
  @override
  String get refreshBoards => '刷新看板列表';
  @override
  String get notConnected => '未连接';
  @override
  String get selectBoard => '选择一个看板';
  @override
  String get selectBoardHint => '左侧是你在 Nextcloud Deck 里的看板。';
  @override
  String get renameBoard => '重命名看板';
  @override
  String get openBoardInWeb => '在网页中打开看板';

  @override
  String columnsAndCards(int stacks, int cards) => '$stacks 列 · $cards 张卡片';
  @override
  String get offlineShowingCache => '离线 · 显示本地缓存';

  @override
  String serverUnavailableShowingCache(int? status) =>
      status == null ? '服务器不可用 · 显示本地缓存' : '服务器不可用（$status）· 显示本地缓存';
  @override
  String lastSync(String ago) => '上次同步 $ago';
  @override
  String get syncNow => '立即同步';

  @override
  String get forceSync => '强制同步';

  @override
  String get syncSection => '同步';

  @override
  String get syncHint => '先把本地改动推上去，再把看板清单和当前看板整份从服务器拉回来。';

  @override
  String get syncNever => '还没同步过';

  @override
  String get syncing => '同步中…';
  @override
  String pendingSync(int count) => '$count 项待同步';
  @override
  String get addCardHint => '卡片标题，回车添加';
  @override
  String get stackNameHint => '列名，例如「待办」「进行中」';
  @override
  String get collapseComposer => '收起（Esc）';
  @override
  String moveToStack(String stack) => '移动到「$stack」';
  @override
  String deleteBoardTitle(String board) => '删除看板「$board」？';
  @override
  String get deleteBoardDetail => '看板会移入服务器回收站，之后可以从侧栏的「看板回收站」恢复。';
  @override
  String deleteStackTitle(String stack) => '删除列「$stack」？';
  @override
  String get deleteStackDetail => '列里的卡片会一起删除，无法撤销。';
  @override
  String deleteCardTitle(String card) => '删除卡片「$card」？';
  @override
  String get deleteCardDetail => '删除后无法恢复。若只是想收起来，用「归档」。';
  @override
  String archiveStackTitle(String stack) => '归档「$stack」里的所有卡片？';
  @override
  String get archiveStackDetail => '列本身保留，卡片会从看板上消失（可在网页里查看归档）。';
  @override
  String get archived => '已归档';
  @override
  String get archivedBoards => '已归档看板';
  @override
  String get archivedCards => '已归档卡片';
  @override
  String get deleteBoard => '删除看板';
  @override
  String get archivedCardsEmpty => '这个看板里没有已归档的卡片。';

  @override
  String archivedStacksHeader(int count) => '已归档列（$count）';
  @override
  String get archivedStacksHint => '归档的列不在看板上显示，卡片都还在。';
  @override
  String archivedStackCards(int count) => '$count 张卡';
  @override
  String get restoreStack => '恢复这一列';
  @override
  String get restore => '恢复';
  @override
  String get boardTrash => '看板回收站';
  @override
  String get boardTrashDetail => '可恢复';
  @override
  String get boardTrashEmpty => '回收站是空的';
  @override
  String restoredBoard(String title) => '已恢复「$title」';
  @override
  String get boardTrashEmptyHint => '删掉的看板会先放在这里，可以直接恢复。';
  @override
  String deletedAt(String when) => '删除于 $when';
  @override
  String dueReminderBody(String board, String stack) => '$board · $stack';
  @override
  String get remindersSection => '到期提醒';
  @override
  @override
  String get notifications => '通知';
  @override
  String get notificationsEmpty => '还没有通知';
  @override
  String get notificationsEmptyDetail =>
      '卡片到期、被指派、有人评论时，服务端会推到这里，系统通知划掉了还能回来翻。';
  @override
  String get markAllRead => '全部已读';
  @override
  String get notificationsOffHint => '「服务器通知」在「我的 → 通知」里是关着的，打开后才会同步新通知。';
  @override
  String get notificationProcessing => '处理中…';
  @override
  String notificationActionFailed(String error) => '处理失败：$error';
  @override
  String notificationPending(int count) => '有 $count 条在等你处理';
  @override
  String get notificationOpenInBrowser => '在浏览器打开';
  @override
  String get notificationHandled => '已处理';
  @override
  String notificationHandledAt(String when) => '已处理 · $when';
  @override
  String get deleteNotification => '删除通知';
  @override
  String updateNoticeTitle(String version) => '有新版本 $version';
  @override
  String get updateNoticeBody => '点开去设置里下载并重启，不影响现在正在做的事。';
  @override
  String get newBoardDialogHint => '名称、颜色、到期提醒一次设好；建好直接打开，之后还能在看板设置里改。';
  @override
  String get boardNameLabel => '名称';
  @override
  String get boardNameFieldHint => '例如：选品开发';
  @override
  String get boardNameHint => '必填 · 最多 100 字';
  @override
  String get notifyDueHint => '提醒走服务端通知，跟随「我的 → 通知」总开关。';
  @override
  String get boardColorLabel => '颜色';
  @override
  String get boardColorHint => '侧栏圆点、看板页头部都取这个颜色。';
  @override
  String get boardCreateNote => '创建后直接进入这块看板';
  @override
  String get createBoardAction => '创建';
  @override
  String get activityLoadMore => '加载更早的活动';
  @override
  String get activityAllLoaded => '已经是最早的活动了';
  @override
  String get notificationToday => '今天';
  @override
  String get notificationYesterday => '昨天';
  @override
  String get serverNotificationsEnabled => '服务器通知';
  @override
  String get serverNotificationsHint =>
      '卡片到期、被指派、有人评论时由服务器推给你。服务器装了 Notify Push 就是实时的，没装就每隔一分多钟查一次。';
  @override
  String get remindersHint => '在卡片到期日发本地通知；只选了日期的卡片在当天 9:00 提醒。';
  @override
  String get remindersEnabled => '开启到期提醒';
  @override
  String get remindersDenied => '系统没有授予通知权限，可以在系统设置里手动打开。';
  @override
  String get remindersUnsupported =>
      '这个平台暂时排不了本地提醒（Windows 的通知插件还在路上），服务器通知照常；到期日仍可以在「到期视图」里看。';
  @override
  String get notificationSettings => '通知';

  @override
  String unreadCommentsBadge(int count) => '未读 $count';
  @override
  String get unreadCommentsTitle => '未读评论';
  @override
  String unreadCommentsDetail(int count) => '$count 条未读';
  @override
  String get unreadCommentsEmpty => '没有未读评论。';
  @override
  String get notificationSettingsHint => '提醒、未读提示和图标角标都在这里，系统通知走各平台自己的通知中心。';
  @override
  String get systemNotificationsSection => '系统通知';
  @override
  String get inAppBadgesSection => '应用内未读提示';
  @override
  String get inAppBadgesHint => '侧栏和标题栏上怎么显示没读的数量。';
  @override
  String get badgeStyleNumber => '数字';
  @override
  String get badgeStyleDot => '红点';
  @override
  String get badgeStyleNone => '不提示';
  @override
  String get appIconBadgeLabel => '应用图标角标';
  @override
  String get appIconBadgeHint => 'Dock 图标上显示未读数，关掉不等于停止收通知。';
  @override
  String get appIconBadgeUnsupported => '系统没有给出可靠的角标接口，角标交给启动器自己决定。';
  @override
  String get notificationsPermissionHint =>
      '通知权限由系统统一管理：没授权时提醒和横幅都不会出现，要改得去系统设置。';
  @override
  String get openSystemSettings => '系统设置';
  @override
  String get systemSettingsFailed => '没能跳到系统设置，请手动打开「通知」设置。';
  @override
  String get searchTitle => '搜索卡片';
  @override
  String get viewColumns => '看板';
  @override
  String get viewDue => '到期';
  @override
  String get viewTimeline => '时间线';
  @override
  String get filter => '筛选';
  @override
  String get filterLabels => '标签';
  @override
  String get filterAssignees => '负责人';
  @override
  String get filterClear => '清除筛选';
  @override
  String get filterTitle => '筛选卡片';
  @override
  String get filterClearAll => '清除全部';
  @override
  String get filterDue => '到期';
  @override
  String get filterDueAny => '任意';
  @override
  String get filterDueOverdue => '已逾期';
  @override
  String get filterDueToday => '今天';
  @override
  String get filterDueThisWeek => '本周内';
  @override
  String get filterDueNone => '无到期';
  @override
  String get filterAssigneeMe => '我';
  @override
  String get filterAssigneeNone => '未指派';
  @override
  String get filterAssigneeOthers => '其他人';
  @override
  String get filterOther => '其他';
  @override
  String get filterHideCompleted => '隐藏已完成';
  @override
  String get filterUnreadOnly => '只看有未读评论';
  @override
  String get filterCollapse => '收起';
  @override
  String get filterEmptyColumn => '筛选中已隐藏这一列的卡片';
  @override
  String filterMatch(int hit, int total) => '匹配 $hit / $total 张卡片';

  // --- 保存的视图 ---
  @override
  String get savedViewsTitle => '保存的视图';
  @override
  String get savedViewsEntry => '视图';
  @override
  String get savedViewsEmpty => '还没有保存的视图。调好筛选和看板模式后，点下方保存。';
  @override
  String get saveCurrentView => '将当前筛选保存为新视图';
  @override
  String get saveView => '保存视图';
  @override
  String get saveViewAs => '另存为新视图';
  @override
  String get updateView => '更新视图';
  @override
  String get exitView => '退出';
  @override
  String get renameView => '重命名';
  @override
  String get deleteView => '删除视图';
  @override
  String deleteViewConfirm(String name) => '删除保存的视图「$name」？不会删除任何卡片。';
  @override
  String get viewNameHint => '视图名称，如：本周紧急';
  @override
  String get viewNameRequired => '请输入视图名称';
  @override
  String get viewModeLabel => '看板模式';
  @override
  String get viewModified => '已修改';
  @override
  String get savedViewLocalNote => '仅保存在本设备，不会同步到服务器';
  @override
  String get viewSavedToast => '视图已保存';
  @override
  String get viewUpdatedToast => '视图已更新';
  @override
  String get viewDeletedToast => '视图已删除';
  @override
  String viewInvalidLabels(int count) => '有 $count 个标签已不存在，已从视图条件中移除';
  @override
  String get moveToAnotherStack => '移到其他列';
  @override
  String cardsCreated(int count) => '已新建 $count 张';
  @override
  String filterShowing(int hit, int total) => '显示 $hit / $total 张';

  @override
  String get dueOverdue => '已逾期';
  @override
  String get dueToday => '今天';
  @override
  String get dueTomorrow => '明天';
  @override
  String get dueThisWeek => '本周内';
  @override
  String get dueLater => '更晚';
  @override
  String get dueNoDate => '没有到期日';
  @override
  String get dueEmpty => '没有符合条件的卡片。';
  @override
  String get timelineEmpty => '还没有到期日，排不进时间线。';
  @override
  String get timelineUnscheduled => '没有到期日';
  @override
  String get timelineToday => '今天';
  @override
  String get timelineOverdueLane => '逾期';
  @override
  @override
  @override
  String get searchHint => '搜索标题和描述';
  @override
  String get searchEmptyHint => '输入关键字，搜到的卡片会按看板分组列出来。';
  @override
  String get searchNoResults => '没有找到匹配的卡片。';
  @override
  String get searchHintDetail => '只搜本地缓存过的看板；刚在别处建的卡片，先同步一次。';

  @override
  String get paletteHint => '搜索卡片、看板或页面命令';
  @override
  String get paletteRecent => '最近打开';
  @override
  String get paletteClearRecent => '清除';
  @override
  String get paletteGroupCards => '卡片';
  @override
  String get paletteGroupBoards => '看板';
  @override
  String get paletteGroupCommands => '页面';
  @override
  String get paletteNoResults => '没有匹配结果';
  @override
  String get paletteSyntaxTitle => '搜索语法';
  @override
  String get paletteCommentTag => '评论';
  @override
  String paletteBoardCards(int count) => '$count 张未归档卡片';
  @override
  String get paletteFooterHint => '↑↓ 选择 · Enter 打开 · Esc 关闭';
  @override
  String get paletteLocalOnly => '仅搜索本机已缓存内容';
  @override
  String get paletteIndexTitle => '搜索索引';
  @override
  String get paletteIndexSubtitle => '重建卡片正文、评论与标签的本地搜索索引';
  @override
  String get paletteRebuild => '重建索引';
  @override
  String get paletteRebuilding => '正在重建…';
  @override
  String paletteRebuildDone(int count) => '已索引 $count 张卡片';
  @override
  String get paletteIndexCompat => '当前环境不支持全文索引，已使用兼容搜索（略慢）。';

  @override
  String get chipDone => '已完成';
  @override
  String get chipToday => '今天';
  @override
  String doneAt(String when) => '完成于 $when';
  @override
  String get myDay => '我的一天';
  @override
  String get myDayAssigned => '指派给我';
  @override
  String get myDayEmpty => '今天没有你的事';
  @override
  String get myDayEmptyHint => '卡片到期在今天、已经逾期，或者有人指派给你，就会出现在这里。';
  @override
  String myDaySummary(int overdue, int today) =>
      overdue == 0 && today == 0 ? '今天没有到期的卡片' : '$overdue 条已逾期，$today 条今天到期';
  @override
  String get markDone => '标记完成';
  @override
  String get markUndone => '取消完成';

  @override
  String get tabDetails => '详情';
  @override
  String tabAttachments(int count) => count > 0 ? '附件 $count' : '附件';
  @override
  String tabComments(int count) => count > 0 ? '评论 $count' : '评论';
  @override
  String get tabActivity => '活动';
  @override
  String get cardTitleHint => '卡片标题';
  @override
  String get descriptionHint => '描述（支持 Markdown，和网页端保持一致）';
  @override
  String get stackField => '所属列';
  @override
  String get dueField => '到期日';
  @override
  String get notSet => '未设置';
  @override
  String get pickDate => '选择';
  @override
  String get clearDate => '清除';
  @override
  String get colorField => '颜色';
  @override
  String get labelsField => '标签';
  @override
  String get noLabelsInBoard => '这个看板还没有标签，可在网页端创建。';
  @override
  String get boardSettings => '看板设置';
  @override
  String get boardSettingsEllipsis => '看板设置…';
  @override
  String get labelsSection => '标签';
  @override
  String get newLabel => '新建标签';
  @override
  String get editLabel => '编辑标签';
  @override
  String get labelNameHint => '标签名称';
  @override
  String get labelColorHint => '颜色，例如 FF7A66';
  @override
  String deleteLabelTitle(String title) => '删除标签「$title」？';
  @override
  String get deleteLabelDetail => '所有卡片都会去掉这个标签，删除后无法恢复。';
  @override
  String get membersSection => '成员与权限';
  @override
  String get addMember => '添加成员';
  @override
  String get memberSearchHint => '搜用户名、组或 Circle';
  @override
  String get permissionEdit => '可编辑';
  @override
  String get permissionShare => '可再分享';
  @override
  String get permissionManage => '可管理';
  @override
  String get noMembersInBoard => '除了拥有者还没有别的成员。';

  // 板级设置（config）
  @override
  String get boardReminderSection => '提醒与日历';
  @override
  String get boardReminderHint => '只影响这块板，改完立刻生效。';
  @override
  String get notifyDueLabel => '到期提醒';
  @override
  String get notifyDueOff => '关闭';
  @override
  String get notifyDueAssigned => '仅指派给我的卡片';
  @override
  String get notifyDueAll => '板上所有卡片';
  @override
  String get boardCalendarLabel => '同步到日历';
  @override
  String get boardCalendarHint => '开启后卡片会作为任务出现在你的日历里。';
  @override
  String get shareeUser => '用户';
  @override
  String get shareeGroup => '组';
  @override
  String get shareeCircle => 'Circle';
  @override
  String get memberOwner => '拥有者';
  @override
  String removeMemberTitle(String name) => '移除「$name」？';
  @override
  String get removeMemberDetail => '移除后对方将无法再访问这个看板。';
  @override
  String get memberNoResult => '没有匹配的用户或组。';
  @override
  String get statusField => '状态';
  @override
  String get statusOpen => '未完成';
  @override
  String get statusDone => '已完成';
  @override
  String get deleteCardConfirm => '删除后无法恢复。';
  @override
  String get archiveCardAction => '归档';
  @override
  String removeAttachmentTitle(String file) => '移除附件「$file」？';
  @override
  String get removeAttachmentDetail => '只是把这个文件从卡片上摘下来，网盘里的文件不会被删除。';

  @override
  String get attachmentShowDeleted => '显示已删除';
  @override
  String get attachmentHideDeleted => '隐藏已删除';
  @override
  String get attachmentDeletedTag => '已删除';
  @override
  String get restoreAttachment => '恢复附件';
  @override
  String get attachmentsEmpty => '这张卡片还没有附件。';
  @override
  String get commentsEmpty => '还没有评论。';
  @override
  String get activityEmpty => '这张卡片还没有活动记录。';
  @override
  String get activityNeedsNetwork => '活动需要联网';
  @override
  String activityError(Object error) => '活动需要联网（$error）';
  @override
  String attachmentsError(Object error) => '读不到附件：$error';
  @override
  String commentReply(String name) => '回复 @$name';
  @override
  String get commentHint => '写条评论…';
  @override
  String get commentSend => '发送';
  @override
  String get commentSending => '发送中…';
  @override
  String get deleteCommentTitle => '删除这条评论？';
  @override
  String get deleteCommentDetail => '删除后无法恢复。';
  @override
  String get deleteCommentPendingDetail => '这条评论还没发出去，删除后不会再同步。';
  @override
  String get commentEdit => '编辑';
  @override
  String get commentEditTitle => '编辑评论';
  @override
  String get commentSave => '保存';
  @override
  String get commentsLoadMore => '加载更早的评论';
  @override
  String errorCommentTooLong(int max) => '评论太长了，请控制在 $max 字以内。';
  @override
  String attachmentLabel(int id) => '附件 #$id';
  @override
  String attachmentSaved(String path) => '已保存到 $path';
  @override
  String attachmentSaveHint(String size) =>
      '这个类型没法就地预览（$size）。保存到本机后可以用别的应用打开。';
  @override
  String get addAttachmentTitle => '添加附件';
  @override
  String get uploadFromDeviceHint => '挑本机文件上传，服务器会存一份';
  @override
  String get uploadFromCloudHint => '从网盘挑已有文件，挂引用不占空间';

  @override
  String get uploadAttachment => '上传附件';
  @override
  String get uploadFromDevice => '从本机选择';
  @override
  String get uploadFromCloud => '从网盘选择';
  @override
  String get filesPickTitle => '网盘文件';
  @override
  String get filesRoot => '网盘';
  @override
  String get filesEmptyFolder => '这个文件夹是空的';
  @override
  String get filesUnreadable => '网盘返回的内容读不懂，可能被代理改写了';
  @override
  String get filesForbidden => '没有权限读网盘文件，应用密码需要允许访问文件';
  @override
  String get filesNotFound => '这个路径在网盘里不存在';
  @override
  String filesFailed(String detail) => '读网盘失败：$detail';
  @override
  String get filesShareHint => '选中的文件会以分享的方式挂到卡片上，原件留在网盘原位，不复制也不占空间。';
  @override
  String get filesShareFailed => '这个文件没能挂到卡片上';
  @override
  String sharedAttachment(String name) => '已挂上「$name」';
  @override
  String get uploadNeedsSyncedCard => '这张卡还没同步到服务器，先同步再传附件';
  @override
  String uploadedAttachment(String name) => '已上传 $name';

  @override
  String get assigneesField => '负责人';
  @override
  String get addAssignee => '添加';
  @override
  String get noAssignees => '还没有负责人';
  @override
  String get noParticipants => '这块板上只有你自己，先在网页端把看板共享给成员';
  @override
  String assigneesLoadFailed(String detail) => '成员列表读取失败：$detail';
  @override
  String removeAssignee(String name) => '取消 $name';

  @override
  String get selectCards => '多选';
  @override
  String selectedCount(int count) => '已选 $count 张';
  @override
  String get archiveSelected => '归档';
  @override
  String get deleteSelected => '删除';
  @override
  String get clearSelection => '取消选择';
  @override
  String get archiveSelectedDone => '已归档选中的卡片';
  @override
  String get selectAllBoard => '全选本板';
  @override
  String get batchHintClick => '点击加选';
  @override
  String get batchHintRange => '点击连选';
  @override
  String get batchHintAll => '全选';
  @override
  String get batchMove => '移动';
  @override
  String get batchAddLabels => '加标签';
  @override
  String get batchRemoveLabels => '移除标签';
  @override
  String get batchDue => '到期';
  @override
  String batchMoveTitle(int count) => '移动 $count 张到';
  @override
  String batchMoveSameHint(int count) => '其中 $count 张已在目标列，将自动跳过。';
  @override
  String batchLabelsTitle(int count) => '批量标签 · $count 张';
  @override
  String get batchTabAdd => '添加标签';
  @override
  String get batchTabRemove => '移除标签';
  @override
  String batchApply(int count) => '应用到 $count 张';
  @override
  String get batchAddLabelsHint => '勾选的标签会并入每张卡片，不会覆盖原有标签。';
  @override
  String get batchRemoveLabelsHint => '将从每张卡片摘除勾选的标签，原本没有的不受影响。';
  @override
  String batchDueTitle(int count) => '设置到期 · $count 张';
  @override
  String batchProgress(int done, int total) => '$done / $total';
  @override
  String get batchResultTitle => '处理完成';
  @override
  String batchSuccess(int count) => '成功 $count 张';
  @override
  String batchSkipped(int count) => '跳过 $count 张（无需变更）';
  @override
  String batchFailed(int count) => '$count 张未能完成，可重试。';
  @override
  String retryFailed(int count) => '仅重试失败项（$count）';
  @override
  String get batchArchiveLargeDetail => '选中数量较多，确定批量归档这些卡片吗？归档后可在看板回收站查看。';

  @override
  String get settings => '设置';
  @override
  String get accounts => '账号';
  @override
  String get settingsIntro => '可以同时登录多台 Nextcloud 或多个用户，点一下就能切换，各账号各自记住打开的看板。';
  @override
  String get backToBoard => '返回看板';
  @override
  String get back => '返回';
  @override
  String get addAccount => '添加账号';
  @override
  String get addAccountDetail => '连另一台 Nextcloud，加完后可以在侧栏账号菜单里随时切换。';
  @override
  String get newAccount => '新账号';
  @override
  String get saveAndConnect => '保存并连接';

  // --- 纯本地空间 ---
  @override
  String get localBadge => '仅保存在本机';
  @override
  String get localSpacesGroup => '本机空间';
  @override
  String get serverAccountsGroup => '服务器账号';
  @override
  String get createLocalSpace => '新建本地空间';
  @override
  String get localSpaceEntry => '先在本机直接使用';
  @override
  String get localSpaceEntrySub => '无需登录，看板和卡片只保存在这台设备';
  @override
  String get localSpaceNameLabel => '空间名称';
  @override
  String get localSpaceNameHint => '例如：个人、求职、装修';
  @override
  String get localSpaceNameRequired => '请输入空间名称';
  @override
  String get localSpaceDefaultName => '我的空间';
  @override
  String get localSpaceCreateIntro =>
      '看板、列、卡片和标签只保存在这台设备上，不会连接服务器。之后可以随时上传到你自己的 Nextcloud。';
  @override
  String get localSpaceDeleteDetail =>
      '将永久删除这个空间在本机的全部看板、列和卡片，且无法恢复；此操作不影响任何服务器数据。';
  @override
  String localSpaceDeleteTitle(String name) => '删除空间「$name」？';
  @override
  String get localSpaceRename => '重命名空间';

  @override
  String get authorizeInBrowser => '在浏览器中授权';
  @override
  String get alreadyHavePassword => '已有应用密码？直接填';
  @override
  String get themeSection => '外观';
  @override
  String get themeSystem => '跟随系统';
  @override
  String get themeLight => '亮色';
  @override
  String get themeDark => '暗色';
  @override
  String get themeHint => '跟随系统时会随着系统的亮暗设置自动切换。';
  @override
  String get feedbackChannel => 'GitHub Issues';
  @override
  String get feedbackSection => '反馈与建议';
  @override
  String get feedbackIntro =>
      '写点东西，提交时会打开 GitHub 的新建 issue 页，标题和正文已经填好。只会带上版本、平台和语言，不会带你的服务器地址、账号或看板内容。';
  @override
  String get feedbackHint => '哪里不对、想要什么功能，说清楚就好';
  @override
  String get feedbackSubmit => '在 GitHub 提交';
  @override
  String get feedbackCopy => '复制内容';
  @override
  String get feedbackCopied => '已复制，可以粘到任何地方';
  @override
  String get feedbackNeedsGithub => '提交需要 GitHub 账号；没有的话先复制内容也行。';
  @override
  String get feedbackLaunchFailed => '打不开浏览器，改用「复制内容」试试';
  @override
  String get feedbackExisting => '看看已有反馈';
  @override
  String get accentSection => '主题色';
  @override
  String get accentHint => '按钮、链接和选中态用这个颜色。底色明暗仍由上面的主题决定。';
  @override
  String get accentBlue => '蓝色';
  @override
  String get accentTeal => '青色';
  @override
  String get accentGreen => '绿色';
  @override
  String get accentAmber => '橙色';
  @override
  String get accentPurple => '紫色';
  @override
  String get accentPink => '粉色';
  @override
  String get textSizeSection => '文字大小';
  @override
  String get textSizeSystem => '跟随系统';
  @override
  String get textSizeSmall => '小';
  @override
  String get textSizeStandard => '标准';
  @override
  String get textSizeLarge => '大';
  @override
  String get textSizeXLarge => '特大';
  @override
  String get textSizeHint => '默认跟随系统字号；想更大或更小可以在这里单独调。';
  @override
  String get contentWidthSection => '内容宽度';

  @override
  String get settingsGroupAppearance => '主题与配色';

  @override
  String get settingsGroupLanguage => '界面语言';

  @override
  @override
  String get settingsGroupSync => '本地优先，联网再同步';

  @override
  String get settingsGroupFeedback => '直接提到开发者那里';

  @override
  String get settingsGroupNotifications => '到期提醒与推送';

  // --- 日志 ---
  @override
  String get logSection => '日志';
  @override
  String get settingsGroupLog => '出问题时把日志发给开发者排查';
  @override
  String get logEnabledLabel => '记录日志';
  @override
  String get logEnabledHint => '记接口请求、同步、日历与报错；关掉即停写，已有日志保留';
  @override
  String get logRetentionLabel => '保留时间';
  @override
  String get logRetentionHint => '超过跨度的日志在下次写入时自动删掉';
  @override
  String get logRetentionTitle => '保留时间';
  @override
  String logDays(int days) => '$days 天';
  @override
  String get logKeep1Hint => '只看今天，最省空间';
  @override
  String get logKeep3Hint => '短期排查';
  @override
  String get logKeep7Hint => '默认：够对照一周内的异常';
  @override
  String get logKeep30Hint => '长期留证，配合更大的上限';
  @override
  String get logMaxLabel => '存储上限';
  @override
  String get logMaxHint => '超了就按最旧的先删，不会撑爆磁盘';
  @override
  String get logMaxTitle => '存储上限';
  @override
  String logMegabytes(int megabytes) => '$megabytes MB';
  @override
  String get logCap2Hint => '只留最近一点';
  @override
  String get logCap10Hint => '默认：正常用几周也到不了';
  @override
  String get logCap50Hint => '排查期用，占空间较多';
  @override
  String get logViewLabel => '查看日志';
  @override
  String get logViewHint => '按级别筛、搜索、跟着最新滚';
  @override
  String get logClearLabel => '清理日志';
  @override
  String get logClearHint => '删掉当前全部日志，不影响设置与缓存';
  @override
  String get logClearTitle => '清理日志';
  @override
  String get logClearConfirm => '全部日志会被删掉，已导出的文件不受影响。';
  @override
  String get logClearAction => '清理';
  @override
  String get logCleared => '日志已清理';
  @override
  String logStatsLabel(int count, String size) => '$count 条 · $size';
  @override
  String get logViewerTitle => '日志';
  @override
  String logViewerSubtitle(int days, int count) => '最近 $days 天 · $count 条';
  @override
  String get logFilterAll => '全部';
  @override
  String get logFilterWarn => '警告';
  @override
  String get logFilterError => '错误';
  @override
  String get logFollow => '跟随最新';
  @override
  String get logFollowOff => '暂停';
  @override
  String get logSearchHint => '搜索路径、状态码或关键字';
  @override
  String get logEmpty => '还没有日志';
  @override
  String get logLoadMore => '加载更早的日志';
  @override
  String get logEarliest => '已经是最早的日志了';
  @override
  String get logEmptyDetail => '用一会儿再回来，或确认「记录日志」是开着的。';
  @override
  String get logExportTooltip => '导出日志';
  @override
  String logExported(String path) => '已导出到 $path';
  @override
  String get logExportFailed => '导出失败，日志目录不可用';
  @override
  String get logClearTooltip => '清空日志';
  @override
  String logFooter(int days, int megabytes, String size) =>
      '保留 $days 天 · 上限 $megabytes MB · 当前 $size';
  @override
  String logLocation(String path) => '位置 $path';

  // --- 应用内通知 ---
  @override
  String inAppNoticeMany(int count) => '$count 条新通知';
  @override
  String inAppDueTitle(int count) => '今天有 $count 张卡到期';
  @override
  String get inAppDueBody => '点这里看「我的一天」';

  // --- 系统日历 ---
  @override
  String get calendarSection => '日历';
  @override
  String get settingsGroupCalendar => '到期日写进系统日历';
  @override
  String get calendarSyncLabel => '同步到系统日历';
  @override
  String get calendarSyncHint => '卡片到期日和系统日历双向同步：在日历里改日期会写回卡片，删掉日程会清空到期日';
  @override
  String get calendarUnsupported => '这个平台不支持写系统日历';
  @override
  String get calendarDenied => '没有日历权限，无法同步';
  @override
  String get calendarTargetLabel => '写入哪个日历';
  @override
  String get calendarTargetHint => '默认写进应用自己建的 Deck Desktop 日历';
  @override
  String get calendarTargetDefault => 'Deck Desktop';
  @override
  String get calendarPickTitle => '选择日历';
  @override
  String get calendarSyncNow => '立即同步';
  @override
  String get calendarSynced => '日历已同步';

  @override
  String get settingsRowTheme => '主题';

  @override
  String get settingsContentWidthRowHint => '列表页（通知、回收站、我的这一天）的行宽';

  @override
  String get settingsRowLanguage => '界面语言';
  @override
  String get contentWidthHint => '通知、回收站、我的一天这类列表页的行宽。定宽居中更好读，全宽能多放几列信息。';
  @override
  String get contentWidthFixed => '定宽';
  @override
  String get contentWidthFull => '全宽';
  @override
  String removeAccountTitle(String label) => '移除账号 $label？';
  @override
  String get removeAccountDetail => '只是从这个客户端移除，Nextcloud 上的数据不受影响；需要时会重新登录。';

  @override
  String get accountLocalTag => '本机';
  @override
  String get accountReconnectTag => '待重连';
  @override
  String accountPendingChanges(int count) => '$count 项改动等待同步';
  @override
  String get accountKeptOfflineHint => '数据保留在本机，重新登录后继续同步';
  @override
  String get logoutKeepData => '退出并保留在本机…';
  @override
  String get logoutKeepTitle => '退出并保留本机数据？';
  @override
  String get logoutKeepDetail =>
      '将清除这台设备上保存的登录密码并断开连接。看板、卡片、标签、设置以及尚未发送的改动都会保留在本机；重新登录同一账号后自动续传。';
  @override
  String logoutKeepPending(int count) =>
      '当前有 $count 项改动等待同步，它们会留在发送队列中，退出期间的新修改也会继续排队。';
  @override
  String get logoutKeepConfirm => '退出并保留';
  @override
  String get removeAccountAndData => '移除账号及数据…';
  @override
  String get deleteLocalSpaceMenu => '删除本机空间…';
  @override
  String get logoutKeptToast => '已退出，数据保留在本机';

  @override
  String get keychainUnavailable => '钥匙串不可用';
  @override
  String get manuallyInstallHint => '把 Deck Desktop 拖进「应用程序」后重试。';
  @override
  String get updateSection => '更新';
  @override
  String get updateCheck => '检查更新';
  @override
  String get updateChecking => '正在检查…';
  @override
  String get updateLatest => '已是最新版本';
  @override
  String get updateDownloading => '正在下载';
  @override
  String updateInstallPercent(int percent) => '正在下载 $percent%';
  @override
  String get updateInstalling => '正在安装，应用会重启…';
  @override
  String get updateRestarting => '正在安装，应用会重启…';
  @override
  String updateAvailable(String version, String size) => '有新版本 $version（$size）';
  @override
  String updateNotes(String version) => 'v$version 的改动';
  @override
  String lastCheckedLabel(String ago) => '上次检查：$ago';
  @override
  String get updateIntro =>
      '自动更新会从 GitHub Releases 下载 dmg，核对 sha256 后替换当前应用并重启。';
  @override
  String get updateDownloadAndInstall => '下载并安装';

  @override
  String get justNow => '刚刚';
  @override
  String minutesAgo(int minutes) => '$minutes 分钟前';
  @override
  String hoursAgo(int hours) => '$hours 小时前';
  @override
  String daysAgo(int days) => '$days 天前';

  @override
  String get trayShow => '显示窗口';
  @override
  String get trayHide => '藏起来';
  @override
  String get trayRefresh => '刷新';
  @override
  String get traySettings => '设置…';
  @override
  String get trayQuit => '退出 Deck';

  @override
  String get errorReadAccounts => '读取本地账号失败';
  @override
  String get errorOfflineLocalCache => '连不上服务器，已改为使用本地缓存。';
  @override
  String get errorUnauthorized => '认证失败，登录可能已失效，去设置里重新登录。';
  @override
  String get authExpiredBanner => '这个账号的登录已失效，点这里重新登录。';
  @override
  String get authExpiredAction => '重新登录';
  @override
  String get errorForbidden => '没有权限执行这个操作。';
  @override
  String get errorNotFound => '对象不存在或已被删除（404）。';
  @override
  String get errorConflict => '卡片在别处被改过，已重新拉取最新版本，请再试一次。';
  @override
  String get errorBadRequest => '请求参数不合法（400）。';
  @override
  String get errorServerRejected => '服务器拒绝了这个请求。';
  @override
  String get errorBadPayload => '返回数据格式不符合预期（期望对象）。';
  @override
  String get errorCert => 'HTTPS 证书校验失败。';
  @override
  String get errorTimeout => '连接超时';
  @override
  String errorNetwork(String baseUrl) => '连不上 $baseUrl，检查地址、网络或反向代理。';
  @override
  String errorRequestFailed(String detail) => '请求失败：$detail';

  @override
  String errorServerUnavailable(int status) =>
      '服务器暂时不可用（$status），过一会儿再试；一直这样就是服务端或前置网关卡住了';
  @override
  String errorServerDetail(String detail) => '服务器拒绝：$detail';
  @override
  String get loginNeedServer => '先填服务器地址，例如 https://cloud.example.com';
  @override
  String get loginFieldsRequired => '服务器地址、用户名、应用密码都要填。';
  @override
  String get loginAuthTimeout => '授权超时，可以再点一次「在浏览器中登录」。';
  @override
  String loginOpenBrowserFailed(String url) => '打不开浏览器，请手动访问：$url';
  @override
  String loginSaveFailed(Object error) => '保存失败：$error';
  @override
  String loginConnectFailed(Object error) => '连接服务器失败：$error';
  @override
  String loginSavedButFailed(Object error) => '登录成功但账号没能保存：$error';
  @override
  String get loginNotNextcloud => '这个地址没有返回登录流程，确认是 Nextcloud 且版本 ≥ 16。';
  @override
  String get loginIncompleteFlow => '登录流程响应不完整，检查服务器地址是否指到了 Nextcloud 根目录。';
  @override
  String get loginAuthFailed => '授权失败，请重试。';
  @override
  String get loginMissingLoginV2 =>
      '服务器上找不到登录流程接口（/index.php/login/v2），确认 Nextcloud 版本 ≥ 16。';
  @override
  String get loginNeedsNoAuth => '服务器要求认证，但这个接口不需要认证——检查地址是否被网关拦截。';
  @override
  String get updateNotFromApp => '不是从 .app 里启动的，无法自动替换。';
  @override
  String get updateParentNotWritable => '当前这个副本没有写权限，无法自动替换。';
  @override
  String get updateNoMacAsset => '这个版本里没找到 macOS 安装包。';
  @override
  String get updateNoAppInPackage => '安装包里没有应用。';
  @override
  String get updateBadReleaseInfo => '发布信息格式不认识。';
  @override
  String get updateNoRelease => '还没有发布过版本（404）。';
  @override
  String get updateChecksumMismatch => '安装包校验失败（sha256 不一致），已删除。';
  @override
  String get updateDragToApplications => '把 Deck Desktop 拖进「应用程序」后重试。';
  @override
  String updateFailed(Object error) => '更新失败：$error';
  @override
  String updateCheckFailed(Object error) => '启动检查失败：$error';
  @override
  String get errorNotLoggedIn => '还没有登录，改不了。';
  @override
  String get errorNeedsNetwork => '这个操作需要联网。';
  @override
  String get errorSavedLocally => '已保存在本地，联网后自动同步。';
  @override
  String get errorCommentQueued => '评论已保存在本地，联网后自动发出。';
  @override
  String errorDeleteAttachment(Object error) => '删除附件失败：$error';
  @override
  String get errorCommentRequiresNetwork => '发表评论需要联网。';
  @override
  String dataTooNew(String from, int supported) =>
      '本地数据来自更新的版本（v$from，当前支持 v$supported），已按只读方式打开。';
  @override
  String get close => '关闭';

  @override
  String noticesMore(int count) => '还有 $count 条通知';

  @override
  String get noticesCollapse => '收起';

  // ---------------------------------------------------------------- 补充
  @override
  String get ok => '确定';
  @override
  String get collapse => '收起';
  @override
  String get manageAccounts => '管理账号…';
  @override
  String get tapToConnect => '点这里连接';
  @override
  String get accountAndSettings => '账号与设置';

  @override
  String get tabToday => '今天';
  @override
  String get tabBoard => '看板';
  @override
  String get tabMe => '我的';
  @override
  String get switchBoard => '切换看板';
  @override
  String get searchBoards => '搜索看板';
  @override
  String get newStack => '新建列';
  @override
  String get newStackEllipsis => '新建列…';
  @override
  String get noStacks => '这个看板还没有列';
  @override
  String get noStacksHint => 'Deck 里的一列就是一个 Stack。';
  @override
  String get noCards => '暂无卡片';
  @override
  String get boardLoadFailed => '打开看板失败';
  @override
  String get boardMenu => '看板操作';
  @override
  String get stackMenu => '列操作';
  @override
  String get add => '添加';
  @override
  String get addCard => '添加卡片';
  @override
  String get editCard => '编辑卡片';
  @override
  String get archiveStackCards => '归档列内卡片';
  @override
  String get renameStack => '重命名列';
  @override
  String get renameStackEllipsis => '重命名列…';
  @override
  String get renameBoardEllipsis => '重命名看板…';
  @override
  String get boardColorEllipsis => '颜色…';
  @override
  String get boardColor => '看板颜色';
  @override
  String get deleteBoardEllipsis => '删除看板…';
  @override
  String get deleteStackEllipsis => '删除列…';
  @override
  String get loginWaitingTitle => '在浏览器里点「授权」';
  @override
  String get loginReopen => '重新打开授权页';
  @override
  String get loginManualTitle => '手动填写';
  @override
  String get loginAppPassword => '应用密码';
  @override
  String get loginConnectWithPassword => '用这个密码连接';
  @override
  String get loginFillServerHint => '还没填服务器地址？在最上面的输入框里填。';

  // ---------------------------------------------------------------- 补充 2
  @override
  String get currentTag => '当前';
  @override
  String get switchAccount => '切换';
  @override
  String get removeAccount => '移除账号';
  @override
  String get donateSection => '请我喝咖啡';
  @override
  String get donateDetail => '赞赏支持';
  @override
  String get donateThanks => '觉得有用的话，请我喝杯咖啡';
  @override
  String get donateHint => '用手机扫码，金额随意，一分也是心意。';
  @override
  String get donateSave => '保存收款码';
  @override
  String get donatesaving => '保存中…';
  @override
  String get donateSaved => '已保存';
  @override
  String donateSaveFailed(String error) => '保存失败：$error';
  @override
  String get donateFooter => '赞赏是纯自愿的。这不会解锁任何功能，也不会改变你在应用里的任何东西。';
  @override
  String get aboutSection => '关于';
  @override
  String get updateFailedPlain => '更新失败。';
  @override
  String get updateAllVersions => '所有版本';
  @override
  String get updateNoNotes => '（这个版本没有写更新说明）';
  @override
  String get updateNothingChecked => '还没检查过';
  @override
  String get authWaitingCompact => '等你在浏览器里点「授权」…';
  @override
  String get authorizeWithBrowser => '用浏览器授权';
  @override
  String get reopen => '重新打开';

  // ---------------------------------------------------------------- 补充 3
  @override
  String get cardSheetTitle => '卡片';
  @override
  String commentsHeader(int count) => '评论（$count）';
  @override
  String get pendingBadge => '待同步';
  @override
  String get reply => '回复';
  @override
  String get deleteComment => '删除评论';
  @override
  String get refreshActivity => '刷新活动';
  @override
  String get loading => '读取中…';
  @override
  String get me => '我';
  @override
  String get openCardInWeb => '在网页端打开这张卡片';
  @override
  String get removeAttachment => '移除附件';

  // ---------------------------------------------------------------- 补充 4
  @override
  String windowTitle(String board, int count) =>
      '$appName · $board · $count 张卡片';

  // ---------------------------------------------------------------- 补充 5
  @override
  String queueOp(String area, String method) {
    final verb = switch (method) {
      'POST' => '新建',
      'PUT' => '更新',
      'DELETE' => '删除',
      _ => method,
    };
    return switch (area) {
      'comments' => method == 'POST' ? '发表评论' : '评论操作',
      'cards' => '$verb卡片',
      'stacks' => '$verb列',
      'boards' => '$verb看板',
      _ => '$method $area',
    };
  }

  @override
  String migratedPrefs(int count) => '偏好设置 $count 项';
  @override
  String get migratedBoardCache => '看板缓存';

  @override
  String unsyncedCount(int count) => '$count 条改动没能同步';
  @override
  String queuedCount(int count) => '还有 $count 条改动在队列里，联网后自动重试';
  @override
  String get unsyncedHint => '服务器拒绝了这些改动（多半是同一个卡片在别处被改过或已删除）。'
      '可以重试把本地这份推上去，或者丢弃改用服务器上的内容。';
  @override
  String get unsyncedRetry => '重试';
  @override
  String get unsyncedDiscard => '丢弃';
  @override
  String get unsyncedDiscardAll => '全部丢弃';
  @override
  String get unsyncedEmpty => '没有待处理的改动';

  // -------------------------------------------------------- 同步状态详情
  @override
  String get syncDetailsTitle => '同步详情';
  @override
  String get syncDetailsSubtitle => '改动先保存在本机，联网后按顺序自动发送；不会上报任何使用数据。';
  @override
  String get syncStatusTitle => '同步状态';
  @override
  String syncOverviewPending(int count) => '$count 项待发送';
  @override
  String syncOverviewFailed(int count) => '$count 项需要处理';
  @override
  String syncOverviewBoth(int pending, int failed) =>
      '$pending 项待发送 · $failed 项需要处理';
  @override
  String get syncOverviewDone => '所有更改已同步';
  @override
  String get syncSectionQueued => '待发送';
  @override
  String get syncSectionFailed => '需要处理';
  @override
  String get syncQueuedHint => '按入队顺序串行发送，失败自动退避重试';
  @override
  String syncAttempts(int count) => '已尝试 $count 次';
  @override
  String syncEnqueuedAgo(String ago) => '入队于 $ago';
  @override
  String get syncWaitingNetwork => '等待网络恢复';
  @override
  String get syncQueuedWaiting => '排队中';
  @override
  String get syncRetryNow => '立即重试';
  @override
  String get syncQueueNoDiscard => '待发送的改动不提供丢弃：它们还没被服务器拒绝，丢弃会丢失尚未发出的修改。'
      '被服务器拒绝的改动会移到「需要处理」，那时再由你重试或丢弃。';
  @override
  String get syncQueueEmpty => '没有待发送的改动';
  @override
  String get syncReauth => '重新登录';
  @override
  String opTitled(String action, String title) => '$action「$title」';
  @override
  String opToTarget(String label, String target) => '$label到「$target」';
  @override
  String get opMoveCard => '移动卡片';

  // ---------------------------------------------------------------- 补充 6
  @override
  String get updateGitHubUnreachable => '连不上 GitHub';
  @override
  String updateCheckHttp(int status) => '查询更新失败（HTTP $status）。';
  @override
  String get updateBadFeed => '发布信息格式不认识。';
  @override
  String get updateDownloadFailed => '下载失败';
  @override
  String get updateMountFailed => '打不开安装包';
  @override
  String get updateUnpackFailed => '解包失败';
  @override
  String get updateReplaceFailed => '启动替换脚本失败';

  // ---------------------------------------------------------------- 补充 7（语言）
  @override
  String get languageSection => '语言';
  @override
  String get languageHint => '默认跟随系统语言；系统语言不是中文时用英语。';
  @override
  String get languageSystem => '跟随系统';
  @override
  String get languageEnglish => 'English';
  @override
  String get languageChinese => '中文';

  // ---------------------------------------------------------------- 补充 8
  @override
  String get versionLabel => '版本';
  @override
  String get serverVersionLoading => '读取中…';
  @override
  String get serverVersionUnknown => '未获取';
  @override
  String get repoLabel => '代码仓库';
  @override
  String get licenseLabel => '许可协议';
  @override
  String get thirdPartyLabel => '第三方组件';
  @override
  String thirdPartyCount(int count) => '$count 个组件';
  @override
  String get thirdPartyIntro =>
      '只列 pubspec 里直接引用的生产依赖，不含被间接带入的包。协议原文都打包在应用里，断网也能看。';
  @override
  String get openRepo => '打开仓库';
  @override
  String get licenseLocalHint => '协议原文离线可看，不需要联网。';
  @override
  String get noLicenseText => '这个组件没有随包附带许可文本。';
  @override
  @override
  String get viewLabel => '视图';
  @override
  String get sidebarCollapse => '收起侧栏';
  @override
  String get sidebarExpand => '展开侧栏';
  @override
  String get deleteActiveAccount => '删除当前账号';
  @override
  String get timelineZoom => '时间轴密度';
  @override
  String get timelineZoomCompact => '紧凑';
  @override
  String get timelineZoomNormal => '标准';
  @override
  String get timelineZoomWide => '宽松';
  @override
  String daysLeft(int days) => '剩 $days 天';
  @override
  String daysOverdue(int days) => '超 $days 天';
  // ---------------------------------------------------------------- 补充 11（Markdown 编辑器）
  @override
  String get mdBold => '加粗';
  @override
  String get mdItalic => '斜体';
  @override
  String get mdUnderline => '下划线';
  @override
  String get mdHeadingMenu => '标题级别';
  @override
  String mdHeading(int level) => '$level 级标题';
  @override
  String get mdTodo => '待办';
  @override
  String get mdBullet => '无序列表';
  @override
  String get mdOrdered => '有序列表';
  @override
  String get mdListMenu => '列表';
  @override
  String get mdLink => '链接';
  @override
  String get mdMore => '更多格式';
  @override
  String get mdWrite => '写';
  @override
  String get mdPreview => '预览';
  @override
  String get mdEmptyPreview => '这里还什么都没有。';

  // ---------------------------------------------------------------- 锁屏
  @override
  String get lockTitle => '已锁定';
  @override
  String get lockWhyStartup => '本次启动后需要解锁';
  @override
  String lockWhyIdle(int minutes) => '空闲 $minutes 分钟后自动锁定';
  @override
  String get lockWhyManual => '已手动锁定';
  @override
  String get lockWhyAccountChanged => '已切换账号，需要重新解锁';
  @override
  String get lockPasswordHint => '输入解锁密码';
  @override
  String get lockUnlock => '解锁';
  @override
  String lockUnlockIn(int seconds) => '解锁（${seconds}s）';
  @override
  String lockWrongPassword(int remaining) => '密码不正确 · 还可尝试 $remaining 次';
  @override
  String lockCoolingDown(int seconds) => '请 $seconds 秒后重试';
  @override
  String get lockTooManyAttempts => '输错次数过多 · 本轮冷却';
  @override
  String get lockBiometricDefault => '用生物认证解锁';
  @override
  String get lockBiometricTouchId => '使用 Touch ID 解锁';
  @override
  String get lockBiometricHello => '使用 Windows Hello 解锁';
  @override
  String get lockBiometricFingerprint => '使用指纹解锁';
  @override
  String get lockForgot => '忘记密码？';
  @override
  String get lockUseAccountPassword => '用 Nextcloud 账号密码解锁';
  @override
  String get lockAccountDialogTitle => '用账号密码解锁';
  @override
  String get lockAccountDialogNote => '输入该账号的应用密码或登录密码；本机存着的凭据会先离线比对，对不上才联网校验。';
  @override
  String get lockAccountLabel => '账号';
  @override
  String get lockAccountPasswordHint => '应用密码或登录密码';
  @override
  String get lockAccountRejected => '账号或密码不正确';
  @override
  String get lockAccountOffline => '连不上服务器，没法在线校验，请改用锁屏密码';
  @override
  String get lockNoPasswordSet => '还没设置解锁密码';

  // ---------------------------------------------------------------- 设置 · 安全
  @override
  String get securitySection => '安全';
  @override
  String get securitySectionHint => '锁屏与解锁方式';
  @override
  String get lockRowTitle => '锁屏';
  @override
  String get lockRowHint => '启动时与空闲后要求解锁';
  @override
  String get lockPasswordRow => '解锁密码';
  @override
  String get lockPasswordSet => '已设置';
  @override
  String get lockPasswordNotSet => '未设置';
  @override
  String get lockBiometricRow => '生物认证';
  @override
  String get lockBiometricRowHintTouch => 'Touch ID 免输密码';
  @override
  String get lockBiometricRowHintGeneric => '生物认证免输密码';
  @override
  String get lockBiometricUnavailable => '此设备没有可用的生物认证';
  @override
  String get lockAutoLockRow => '自动锁屏';
  @override
  String lockMinutes(int minutes) => '$minutes 分钟';
  @override
  String get lockNever => '从不（仅启动时锁）';
  @override
  String get lockNow => '立即锁定';
  @override
  String get lockNeedPasswordFirst => '先设置解锁密码';
  @override
  String get lockSetPasswordTitle => '设置解锁密码';
  @override
  String get lockSetPasswordSubtitle => '锁屏时用它解锁，只存在本机';
  @override
  String get lockChangePasswordTitle => '修改解锁密码';
  @override
  String get lockCurrentPassword => '当前密码';
  @override
  String get lockNewPassword => '新密码';
  @override
  String get lockRepeatPassword => '再输一次';
  @override
  String get lockPasswordMismatch => '两次输入不一致';
  @override
  String get lockPasswordTooShort => '至少 6 个字符';
  @override
  String lockStrength(int level) => level <= 0 ? '弱' : (level == 1 ? '中' : '强');
  @override
  String get lockPasswordNote => '只用于解锁本机应用，不上传服务器、不参与账号登录。';
  @override
  String get lockPasswordForgetHint => '忘记密码时，可以用 Nextcloud 账号密码强行解锁。';
  @override
  String get lockPasswordWrongCurrent => '当前密码不正确';

  @override
  String get accountSection => '账号';
  @override
  String get accountSectionHint => '显示名、头像、状态都存在服务器上';
  @override
  String get profileTitle => '个人资料';
  @override
  String get profileReadonlyMeta => '只读 · 由服务器提供';
  @override
  String get profileRowOnlineStatus => '在线状态';
  @override
  String get profileRowStatusMessage => '状态消息';
  @override
  String get profileRowAvatar => '头像';
  @override
  String get profileRowAvatarChange => '更换…';
  @override
  String get profileRowManageAccounts => '账号管理';
  @override
  String get presenceOnline => '在线';
  @override
  String get presenceOnlineHint => '正常接收通知';
  @override
  String get presenceAway => '离开';
  @override
  String get presenceAwayHint => '暂时不在，回来再改';
  @override
  String get presenceDnd => '勿扰';
  @override
  String get presenceDndHint => '不弹对方的消息提醒';
  @override
  String get presenceInvisible => '隐身';
  @override
  String get presenceInvisibleHint => '显示为离线，仍可正常收到通知';
  @override
  String get presenceOffline => '离线';

  @override
  String get userStatusTitle => '在线状态';
  @override
  String get userStatusSubtitle => '别人在分享列表、头像旁边看到的就是这个';
  @override
  String get statusMessageLabel => '状态消息';
  @override
  String get statusMessageHint => '写一句你在做什么…';
  @override
  String get statusMessageClear => '清除';
  @override
  String get statusKeepLabel => '保留多久';
  @override
  String get statusKeepForever => '一直显示';
  @override
  String get statusKeep30m => '30 分钟后清除';
  @override
  String get statusKeep1h => '1 小时后清除';
  @override
  String get statusKeep4h => '4 小时后清除';
  @override
  String get statusKeepToday => '今天结束清除';
  @override
  String get statusSaved => '状态已更新';
  @override
  String get statusSaveFailed => '状态没存上';

  @override
  String get profileGroupAbout => '资料';
  @override
  String get profileFieldDisplayName => '显示名';
  @override
  String get profileFieldEmail => '邮箱';
  @override
  String get profileFieldPhone => '电话';
  @override
  String get profileFieldAddress => '地址';
  @override
  String get profileFieldWebsite => '个人主页';
  @override
  String get profileFieldTwitter => 'Twitter';
  @override
  String get profileFieldBluesky => 'Bluesky';
  @override
  String get profileFieldFediverse => 'Fediverse';
  @override
  String get profileFieldOrganisation => '组织';
  @override
  String get profileFieldRole => '职务';
  @override
  String get profileFieldHeadline => '一句话介绍';
  @override
  String get profileFieldBiography => '简介';
  @override
  String get profileFieldPronouns => '代词';
  @override
  String get profileGroupAccount => '账号';
  @override
  String get profileFieldGroups => '所在组';
  @override
  String get profileFieldLanguage => '语言 / 时区';
  @override
  String get profileFieldLastLogin => '最后登录';
  @override
  String get profileGroupStorage => '存储';
  @override
  String get profileQuotaUsed => '已用';
  @override
  String get profileQuotaUnlimited => '配额无限制';
  @override
  String get profileEditOnServer => '在服务器上编辑';
  @override
  String get profileLockNote =>
      '这些字段这里改不了：Nextcloud 改资料要求先在网页里输一次登录密码做确认（应用密码不算）。状态和头像不受这条限制，在上一页直接改。';
  @override
  String get profileEmpty => '服务器没有提供资料字段';
  @override
  String get errorProfileLoad => '资料加载失败';
  @override
  String get profileAdminTag => '管理员';

  @override
  String get avatarDialogTitle => '更换头像';
  @override
  String get avatarDialogSubtitle => '头像存在你的服务器上，这里只是替你把图片传上去';
  @override
  String get avatarPick => '选择图片…';
  @override
  String get avatarRestore => '恢复默认';
  @override
  String get avatarUpload => '上传';
  @override
  String get avatarFormatHint => 'PNG / JPG · 建议 512×512 · 会自动裁成正方形';
  @override
  String get avatarUploaded => '头像已更新';
  @override
  String get avatarRestored => '已恢复默认头像';
  @override
  String get avatarPickFirst => '先选一张图片';
  @override
  String get avatarTooLarge => '图片不能超过 2 MB';
  @override
  String get avatarSessionRejected => '服务器没给这次上传放行，可能需要重新登录';

  // ============================================================ 番茄钟
  @override
  String get pomoEntry => '专注';
  @override
  String get pomoTitle => '番茄钟';
  @override
  String get pomoPhaseFocus => '专注';
  @override
  String get pomoPhaseShort => '短休息';
  @override
  String get pomoPhaseLong => '长休息';
  @override
  String get pomoHintFocusRunning => '专注中 · 别被打断';
  @override
  String get pomoHintFocusPaused => '已暂停';
  @override
  String get pomoHintBreakRunning => '休息一下';
  @override
  String get pomoHintBreakPaused => '休息已暂停';
  @override
  String get pomoHintReady => '准备开始';
  @override
  String pomoCompletedPercent(int percent) => '已完成 $percent%';
  @override
  String pomoCycleProgress(int index, int total) => '第 $index / $total 个番茄';
  @override
  String get pomoStart => '开始';
  @override
  String get pomoPause => '暂停';
  @override
  String get pomoResume => '继续';
  @override
  String get pomoSkip => '跳过';
  @override
  String get pomoReset => '重置';
  @override
  String get pomoStop => '停止';
  @override
  String get pomoTodayCount => '今日番茄';
  @override
  String get pomoTodayFocus => '专注时长';
  @override
  String get pomoTodayTasks => '关联任务';
  @override
  String get pomoPickCard => '关联卡片';
  @override
  String get pomoNoLinkedCard => '不关联卡片';
  @override
  String get pomoUnlinkCard => '取消关联';
  @override
  String get pomoSearchCardHint => '搜索卡片标题';
  @override
  String get pomoNoCardFound => '没有匹配的卡片';
  @override
  String pomoCardSubtitle(String board, String stack) => '$board / $stack';
  @override
  String get pomoStats => '统计';
  @override
  String get pomoRangeWeek => '周';
  @override
  String get pomoRangeMonth => '月';
  @override
  String get pomoRangeAll => '全部';
  @override
  String get pomoStatCount => '番茄数';
  @override
  String get pomoStatDuration => '专注时长';
  @override
  String get pomoStatDailyAvg => '日均(分)';
  @override
  String get pomoStatStreak => '连续天数';
  @override
  String get pomoTaskRanking => '任务分布';
  @override
  String get pomoNoStats => '这段时间还没有完成的番茄';
  @override
  String get pomoUnlinkedTask => '未关联卡片';
  @override
  String get pomoCsvExport => '导出 CSV';
  @override
  String get pomoSettingsTitle => '番茄钟设置';
  @override
  String get pomoSectionDuration => '时长（分钟）';
  @override
  String get pomoSetFocus => '专注';
  @override
  String get pomoSetShort => '短休息';
  @override
  String get pomoSetLong => '长休息';
  @override
  String get pomoSetLongEvery => '每 N 个番茄长休息';
  @override
  String get pomoSectionAuto => '自动与提醒';
  @override
  String get pomoAutoBreak => '自动开始休息';
  @override
  String get pomoAutoFocus => '休息结束自动开始专注';
  @override
  String get pomoEndNotify => '结束时通知与提示音';
  @override
  String get pomoSectionRecords => '记录与同步';
  @override
  String get pomoSyncToggle => '同步到 Nextcloud';
  @override
  String get pomoSyncSubtitle => '把专注记录以文件存到你自己的网盘';
  @override
  String get pomoSyncDir => '同步目录';
  @override
  String get pomoSyncNow => '立即同步';
  @override
  String get pomoSyncing => '正在同步…';
  @override
  String get pomoSyncNever => '尚未同步';
  @override
  String pomoLastSync(String time, int count) => '上次同步 $time · $count 条已备份';
  @override
  String pomoSyncFailed(String error) => '同步失败：$error';
  @override
  String get pomoExportCsv => '导出为 CSV';
  @override
  String get pomoClearLocal => '清除本机记录';
  @override
  String get pomoClearConfirmTitle => '清除本机专注记录？';
  @override
  String get pomoClearConfirmBody => '只会删除这台设备上的统计记录；已经同步到网盘的文件不会被删除。';
  @override
  String get pomoCleared => '已清除本机记录';
  @override
  String get pomoSyncDirPick => '选择同步目录';
  @override
  String get pomoTrayIdle => '番茄钟 · 未开始';
  @override
  String get pomoTrayStartFocus => '开始专注';
  @override
  String get pomoTrayPause => '暂停';
  @override
  String get pomoTrayResume => '继续';
  @override
  String get pomoTraySkip => '跳过本阶段';
  @override
  String get pomoTrayStop => '停止并结束';
  @override
  String get pomoTrayOpen => '打开专注页';
  @override
  String get pomoNotifyFocusDoneTitle => '专注结束';
  @override
  String get pomoNotifyFocusDoneBody => '起来活动一下，休息时间到了';
  @override
  String get pomoNotifyBreakDoneTitle => '休息结束';
  @override
  String get pomoNotifyBreakDoneBody => '回来继续专注吧';
  @override
  String get pomoMiniBreak => '休息中';
  @override
  String get pomoMiniPaused => '已暂停';
  @override
  String get pomoCsvSaved => 'CSV 已导出';
  @override
  String get pomoCsvEmpty => '还没有可导出的记录';
  @override
  String get pomoCsvColStart => '开始时间';
  @override
  String get pomoCsvColEnd => '结束时间';
  @override
  String get pomoCsvColKind => '类型';
  @override
  String get pomoCsvColPlanned => '计划秒数';
  @override
  String get pomoCsvColActual => '实际秒数';
  @override
  String get pomoCsvColStatus => '状态';
  @override
  String get pomoCsvColIndex => '番茄序号';
  @override
  String get pomoCsvColBoard => '看板';
  @override
  String get pomoCsvColStack => '列';
  @override
  String get pomoCsvColCard => '卡片';
  @override
  String get pomoEnableTitle => '启用番茄钟';
  @override
  String get pomoEnableSubtitle => '关闭后侧栏、托盘和计时悬浮条等入口全部隐藏，进行中的计时会暂停并撤销提醒';
  @override
  String get pomoFolderTitle => '选择同步文件夹';
  @override
  String get pomoFolderSelectHere => '选择当前文件夹';
  @override
  String get pomoFolderNew => '新建文件夹';
  @override
  String get pomoFolderNewHint => '文件夹名称';
  @override
  String get pomoFolderEmpty => '这个文件夹是空的';
  @override
  String get pomoFolderRoot => '文件根目录';
  @override
  String get pomoFolderManual => '手动输入路径';
  @override
  String get pomoFolderResetDefault => '恢复默认目录';
  @override
  String get pomoFolderLoadFailed => '读取文件夹失败';
  @override
  String get pomoFolderCreateFailed => '创建文件夹失败';
}
