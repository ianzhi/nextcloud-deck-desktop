// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:ui';
import 'package:flutter_nc_deck/src/i18n/strings_en.dart';
import 'package:flutter_nc_deck/src/i18n/strings_zh.dart';

/// 应用文案。中英两套实现，界面与 core 层共用同一份。
///
/// 为什么不用 gen-l10n：
/// - core 层（更新器、API 客户端、数据迁移）没有 `BuildContext`，也要说人话；
///   这里用一个 [current] 全局句柄，界面和 core 走同一套文案，不会一半中文一半英文。
/// - 文案集中在两个类里，加语言就是再写一个实现，不引入构建步骤。
///
/// 约定：新增文案先在 `DeckStrings` 里加 getter（或带参方法），再补 en / zh 两个实现。
abstract class DeckStrings {
  const DeckStrings();

  /// 当前生效的文案。启动时由 `main()` 按系统语言设定；
  /// 界面层用 `context.s`，它优先取 [DeckStringsScope] 里的实例。
  static DeckStrings current = const ZhStrings();

  /// 按语言选实现：只认中文，其它一律英文（项目约定：缺失时回退英语）。
  static DeckStrings forLocale(Locale? locale) =>
      locale?.languageCode == 'zh' ? const ZhStrings() : const EnStrings();

  /// 系统语言 → 应用语言。中文（含 zh_TW/zh_HK）走中文，其余英文。
  static Locale resolve(Locale system) =>
      system.languageCode == 'zh' ? const Locale('zh') : const Locale('en');

  // ---------------------------------------------------------------- 通用
  String get cancel;
  String get save;
  String get delete;
  String get archive;
  String get edit;
  String get retry;
  String get refresh;
  String get none;
  String get untitled;
  String get cardMenu;
  String get openInWeb;

  // ---------------------------------------------------------------- 登录页
  String get loginTitle;
  String get loginSubtitle;
  String get loginServerHint;
  String get loginUserHint;
  String get loginInBrowser;
  String get loginManualToggle;
  String get loginWaitingAuth;
  String get loginBrowserNote;
  String get loginFooterNote;

  // ---------------------------------------------------------------- 侧栏 / 看板列表
  String get boards;
  String get boardsEmpty;
  String get boardsEmptyHint;
  String get newBoard;
  String get newBoardHint;
  String get refreshBoards;
  String get notConnected;
  String get selectBoard;
  String get selectBoardHint;
  String get renameBoard;
  String get openBoardInWeb;

  // ---------------------------------------------------------------- 看板
  String columnsAndCards(int stacks, int cards);
  String get offlineShowingCache;

  /// 网是通的，但服务器/网关答不上来（5xx）；页面继续用本地缓存。
  String serverUnavailableShowingCache(int? status);
  String lastSync(String ago);
  String get syncNow;

  /// 顶部刷新按钮：立刻把本地改动推上去、再把服务器数据整份拉回来。
  String get forceSync;

  /// 设置页的同步分组标题与说明。
  String get syncSection;
  String get syncHint;
  String get syncNever;

  /// 同步进行中（按钮转圈时的提示）。
  String get syncing;
  String pendingSync(int count);
  String get addCardHint;
  String get stackNameHint;
  String get collapseComposer;
  String moveToStack(String stack);
  String deleteBoardTitle(String board);
  String get deleteBoardDetail;
  String deleteStackTitle(String stack);
  String get deleteStackDetail;
  String deleteCardTitle(String card);
  String get deleteCardDetail;
  String archiveStackTitle(String stack);
  String get archiveStackDetail;
  String get archived;
  String get archivedBoards;
  String get archivedCards;
  String get deleteBoard;
  String get archivedCardsEmpty;

  /// 已归档列：折叠区标题，带列数。
  String archivedStacksHeader(int count);
  String get archivedStacksHint;

  /// 已归档列里一行的卡片数说明。
  String archivedStackCards(int count);
  String get restoreStack;
  String get restore;
  String get boardTrash;
  String get boardTrashDetail;
  String get boardTrashEmpty;
  String get boardTrashEmptyHint;
  String restoredBoard(String title);
  String deletedAt(String when);
  String dueReminderBody(String board, String stack);
  String get remindersSection;
  String get serverNotificationsEnabled;
  String get notifications;
  String get notificationsEmpty;
  String get notificationsEmptyDetail;
  String get markAllRead;
  String get notificationsOffHint;
  String get notificationToday;
  String get notificationYesterday;
  String get serverNotificationsHint;
  String get remindersHint;
  String get remindersEnabled;
  String get remindersDenied;
  String get remindersUnsupported;
  String get notificationSettings;

  /// 通知上的动作正在执行。
  String get notificationProcessing;

  /// 动作执行失败。
  String notificationActionFailed(String error);

  /// 列表顶部「有 N 条在等你处理」。
  String notificationPending(int count);

  /// 动作只能交给浏览器时用的按钮/提示。
  String get notificationOpenInBrowser;

  /// 询问式动作已经点过（按钮锁上，条目留着回看）。
  String get notificationHandled;

  /// 「已处理 · 3 分钟前」。
  String notificationHandledAt(String when);

  /// 删除一条通知（桌面 hover 图标 / 右键菜单）。
  String get deleteNotification;

  /// 更新提示（应用内浮层）：标题带版本号。
  String updateNoticeTitle(String version);

  /// 更新提示：告诉用户去哪儿更新。
  String get updateNoticeBody;

  /// 新建看板弹窗：说明行。
  String get newBoardDialogHint;
  String get boardNameLabel;
  String get boardNameFieldHint;
  String get boardNameHint;

  /// 到期提醒那一行的小字（走服务端通知）。
  String get notifyDueHint;
  String get boardColorLabel;
  String get boardColorHint;
  String get boardCreateNote;
  String get createBoardAction;

  /// 活动流继续往前翻。
  String get activityLoadMore;

  /// 活动流已经到底。
  String get activityAllLoaded;

  /// 卡片上的未读评论角标。
  String unreadCommentsBadge(int count);
  String get unreadCommentsTitle;
  String unreadCommentsDetail(int count);
  String get unreadCommentsEmpty;
  String get notificationSettingsHint;
  String get systemNotificationsSection;
  String get inAppBadgesSection;
  String get inAppBadgesHint;
  String get badgeStyleNumber;
  String get badgeStyleDot;
  String get badgeStyleNone;
  String get appIconBadgeLabel;
  String get appIconBadgeHint;
  String get appIconBadgeUnsupported;
  String get notificationsPermissionHint;
  String get openSystemSettings;
  String get systemSettingsFailed;
  String get searchTitle;
  String get viewColumns;
  String get viewDue;
  String get viewTimeline;

  /// 头部漏斗按钮上的字。
  String get filter;
  String get filterLabels;
  String get filterAssignees;
  String get filterClear;

  /// 筛选面板（看板头部漏斗按钮打开的那一块）。
  String get filterTitle;
  String get filterClearAll;
  String get filterDue;
  String get filterDueAny;
  String get filterDueOverdue;
  String get filterDueToday;
  String get filterDueThisWeek;
  String get filterDueNone;
  String get filterAssigneeMe;
  String get filterAssigneeNone;
  String get filterAssigneeOthers;
  String get filterOther;
  String get filterHideCompleted;
  String get filterUnreadOnly;
  String get filterCollapse;
  String get filterEmptyColumn;

  /// 「匹配 2 / 12 张卡片」。
  String filterMatch(int hit, int total);

  // --- 保存的视图（板内筛选 + 看板模式预设，仅本机） ---
  String get savedViewsTitle;
  String get savedViewsEntry;
  String get savedViewsEmpty;
  String get saveCurrentView;
  String get saveView;
  String get saveViewAs;
  String get updateView;
  String get exitView;
  String get renameView;
  String get deleteView;
  String deleteViewConfirm(String name);
  String get viewNameHint;
  String get viewNameRequired;
  String get viewModeLabel;
  String get viewModified;
  String get savedViewLocalNote;
  String get viewSavedToast;
  String get viewUpdatedToast;
  String get viewDeletedToast;
  String viewInvalidLabels(int count);

  /// 筛选条右侧的「显示 2 / 12 张」。
  String filterShowing(int hit, int total);

  String get dueOverdue;
  String get dueToday;
  String get dueTomorrow;
  String get dueThisWeek;
  String get dueLater;
  String get dueNoDate;
  String get dueEmpty;
  String get timelineEmpty;
  String get timelineUnscheduled;
  String get timelineToday;
  String get timelineOverdueLane;
  String get searchHint;
  String get searchEmptyHint;
  String get searchNoResults;
  String get searchHintDetail;

  // ---------------------------------------------------------------- 命令面板
  String get paletteHint;
  String get paletteRecent;
  String get paletteClearRecent;
  String get paletteGroupCards;
  String get paletteGroupBoards;
  String get paletteGroupCommands;
  String get paletteNoResults;
  String get paletteSyntaxTitle;
  String get paletteCommentTag;
  String paletteBoardCards(int count);
  String get paletteFooterHint;
  String get paletteLocalOnly;
  String get paletteIndexTitle;
  String get paletteIndexSubtitle;
  String get paletteRebuild;
  String get paletteRebuilding;
  String paletteRebuildDone(int count);
  String get paletteIndexCompat;

  // ---------------------------------------------------------------- 卡片磁贴
  String get chipDone;
  String get chipToday;
  String doneAt(String when);
  String get myDay;
  String get myDayAssigned;
  String get myDayEmpty;
  String get myDayEmptyHint;

  String myDaySummary(int overdue, int today);
  String get markDone;
  String get markUndone;

  // ---------------------------------------------------------------- 卡片详情
  String get tabDetails;
  String tabAttachments(int count);
  String tabComments(int count);
  String get tabActivity;
  String get cardTitleHint;
  String get descriptionHint;
  String get stackField;
  String get dueField;
  String get notSet;
  String get pickDate;
  String get clearDate;
  String get colorField;
  String get labelsField;
  String get noLabelsInBoard;
  String get boardSettings;
  String get boardSettingsEllipsis;
  String get labelsSection;
  String get newLabel;
  String get editLabel;
  String get labelNameHint;
  String get labelColorHint;
  String deleteLabelTitle(String title);
  String get membersSection;
  String get addMember;
  String get memberSearchHint;
  String get permissionEdit;
  String get permissionShare;
  String get permissionManage;
  String get noMembersInBoard;

  // 板级设置（config）
  String get boardReminderSection;
  String get boardReminderHint;
  String get notifyDueLabel;
  String get notifyDueOff;
  String get notifyDueAssigned;
  String get notifyDueAll;
  String get boardCalendarLabel;
  String get boardCalendarHint;
  String get shareeUser;
  String get shareeGroup;
  String get shareeCircle;
  String get memberOwner;
  String removeMemberTitle(String name);
  String get removeMemberDetail;
  String get memberNoResult;
  String get deleteLabelDetail;
  String get statusField;
  String get statusOpen;
  String get statusDone;
  String get deleteCardConfirm;
  String get archiveCardAction;
  String removeAttachmentTitle(String file);
  String get removeAttachmentDetail;
  String get attachmentShowDeleted;
  String get attachmentHideDeleted;
  String get attachmentDeletedTag;
  String get restoreAttachment;
  String get attachmentsEmpty;
  String get commentsEmpty;
  String get activityEmpty;
  String get activityNeedsNetwork;
  String activityError(Object error);
  String attachmentsError(Object error);
  String commentReply(String name);
  String get commentHint;
  String get commentSend;
  String get commentSending;
  String get deleteCommentTitle;
  String get deleteCommentDetail;
  String get deleteCommentPendingDetail;
  String get commentEdit;
  String get commentEditTitle;
  String get commentSave;

  /// 评论翻页：拉下一页更早的评论。
  String get commentsLoadMore;

  /// 评论正文超过上限（服务端限制 1000 字）。
  String errorCommentTooLong(int max);
  String attachmentLabel(int id);
  String attachmentSaved(String path);
  String attachmentSaveHint(String size);
  String get addAttachmentTitle;
  String get uploadFromDeviceHint;
  String get uploadFromCloudHint;

  // ---------------------------------------------------------------- 附件上传
  String get uploadAttachment;
  String get uploadFromDevice;
  String get uploadFromCloud;
  String get filesPickTitle;
  String get filesRoot;
  String get filesEmptyFolder;
  String get filesUnreadable;
  String get filesForbidden;
  String get filesNotFound;
  String filesFailed(String detail);
  String get filesShareHint;
  String get filesShareFailed;
  String sharedAttachment(String name);
  String get uploadNeedsSyncedCard;
  String uploadedAttachment(String name);

  // ---------------------------------------------------------------- 负责人
  String get assigneesField;
  String get addAssignee;
  String get noAssignees;
  String get noParticipants;
  String assigneesLoadFailed(String detail);
  String removeAssignee(String name);

  // ---------------------------------------------------------------- 多选
  String get selectCards;
  String selectedCount(int count);
  String get archiveSelected;
  String get deleteSelected;
  String get clearSelection;
  String get archiveSelectedDone;
  String get selectAllBoard;
  String get batchHintClick;
  String get batchHintRange;
  String get batchHintAll;
  String get batchMove;
  String get batchAddLabels;
  String get batchRemoveLabels;
  String get batchDue;
  String batchMoveTitle(int count);
  String batchMoveSameHint(int count);
  String batchLabelsTitle(int count);
  String get batchTabAdd;
  String get batchTabRemove;
  String batchApply(int count);
  String get batchAddLabelsHint;
  String get batchRemoveLabelsHint;
  String batchDueTitle(int count);
  String batchProgress(int done, int total);
  String get batchResultTitle;
  String batchSuccess(int count);
  String batchSkipped(int count);
  String batchFailed(int count);
  String retryFailed(int count);
  String get batchArchiveLargeDetail;

  // ---------------------------------------------------------------- 设置页
  String get settings;
  String get accounts;
  String get settingsIntro;
  String get backToBoard;
  String get back;
  String get addAccount;

  /// 添加账号弹窗里的一行说明。
  String get addAccountDetail;
  String get newAccount;
  String get saveAndConnect;

  // --- 纯本地空间（不连服务器，数据只在本机） ---
  String get localBadge;
  String get localSpacesGroup;
  String get serverAccountsGroup;
  String get createLocalSpace;
  String get localSpaceEntry;
  String get localSpaceEntrySub;
  String get localSpaceNameLabel;
  String get localSpaceNameHint;
  String get localSpaceNameRequired;
  String get localSpaceDefaultName;
  String get localSpaceCreateIntro;
  String get localSpaceDeleteDetail;
  String localSpaceDeleteTitle(String name);
  String get localSpaceRename;
  String get authorizeInBrowser;
  String get alreadyHavePassword;
  String get themeSection;
  String get themeSystem;
  String get themeLight;
  String get themeDark;
  String get themeHint;
  String get feedbackChannel;
  String get feedbackSection;
  String get feedbackIntro;
  String get feedbackHint;
  String get feedbackSubmit;
  String get feedbackCopy;
  String get feedbackCopied;
  String get feedbackNeedsGithub;
  String get feedbackLaunchFailed;
  String get feedbackExisting;
  String get accentSection;
  String get accentHint;
  String get accentBlue;
  String get accentTeal;
  String get accentGreen;
  String get accentAmber;
  String get accentPurple;
  String get accentPink;
  String get textSizeSection;
  String get textSizeSystem;
  String get textSizeSmall;
  String get textSizeStandard;
  String get textSizeLarge;
  String get textSizeXLarge;
  String get textSizeHint;

  /// 列表页内容宽度：定宽居中 / 全宽拉满。
  String get contentWidthSection;

  /// 设置页每个分组标题右边的一句灰字说明（设计稿 04 帧）。
  String get settingsGroupAppearance;
  String get settingsGroupLanguage;
  String get settingsGroupSync;
  String get settingsGroupFeedback;
  String get settingsGroupNotifications;

  // --- 日志 ---
  String get logSection;
  String get settingsGroupLog;
  String get logEnabledLabel;
  String get logEnabledHint;
  String get logRetentionLabel;
  String get logRetentionHint;
  String get logRetentionTitle;
  String logDays(int days);
  String get logKeep1Hint;
  String get logKeep3Hint;
  String get logKeep7Hint;
  String get logKeep30Hint;
  String get logMaxLabel;
  String get logMaxHint;
  String get logMaxTitle;
  String logMegabytes(int megabytes);
  String get logCap2Hint;
  String get logCap10Hint;
  String get logCap50Hint;
  String get logViewLabel;
  String get logViewHint;
  String get logClearLabel;
  String get logClearHint;
  String get logClearTitle;
  String get logClearConfirm;
  String get logClearAction;
  String get logCleared;
  String logStatsLabel(int count, String size);
  String get logViewerTitle;
  String logViewerSubtitle(int days, int count);
  String get logFilterAll;
  String get logFilterWarn;
  String get logFilterError;
  String get logFollow;
  String get logFollowOff;
  String get logSearchHint;
  String get logEmpty;
  String get logLoadMore;
  String get logEarliest;
  String get logEmptyDetail;
  String get logExportTooltip;
  String logExported(String path);
  String get logExportFailed;
  String get logClearTooltip;
  String logFooter(int days, int megabytes, String size);
  String logLocation(String path);

  // --- 应用内通知 ---
  String inAppNoticeMany(int count);
  String inAppDueTitle(int count);
  String get inAppDueBody;

  // --- 系统日历 ---
  String get calendarSection;
  String get settingsGroupCalendar;
  String get calendarSyncLabel;
  String get calendarSyncHint;
  String get calendarUnsupported;
  String get calendarDenied;
  String get calendarTargetLabel;
  String get calendarTargetHint;
  String get calendarTargetDefault;
  String get calendarPickTitle;
  String get calendarSyncNow;
  String get calendarSynced;

  /// 设置页里的行标题：分组叫「外观」，行叫「主题」；分组叫「语言」，行叫「界面语言」。
  String get settingsRowTheme;
  String get settingsRowLanguage;

  /// 「内容宽度」行下面那行小字，设计稿用的是短句，不是整段说明。
  String get settingsContentWidthRowHint;
  String get contentWidthHint;
  String get contentWidthFixed;
  String get contentWidthFull;
  String removeAccountTitle(String label);
  String get removeAccountDetail;

  // --- 统一账号列表：类型标签、退出保留 ---
  /// 名称后的短标签：纯本机空间。
  String get accountLocalTag;

  /// 名称后的短标签：已退出登录但数据与队列保留在本机，等待重新连接。
  String get accountReconnectTag;

  /// 待重连账号副标题里的待发计数。
  String accountPendingChanges(int count);

  /// 待重连账号没有待发队列时的副标题。
  String get accountKeptOfflineHint;

  /// 账号行菜单：退出登录但保留本机数据。
  String get logoutKeepData;

  String get logoutKeepTitle;
  String get logoutKeepDetail;

  /// 退出确认弹窗里的待发队列提示（带数量）。
  String logoutKeepPending(int count);

  String get logoutKeepConfirm;

  /// 账号行菜单：删除账号/本机空间及其本地数据（红色危险项）。
  String get removeAccountAndData;
  String get deleteLocalSpaceMenu;

  /// 退出保留成功后的轻提示。
  String get logoutKeptToast;

  String get keychainUnavailable;
  String get manuallyInstallHint;
  String get updateSection;
  String get updateCheck;
  String get updateChecking;
  String get updateLatest;
  String get updateDownloading;
  String updateInstallPercent(int percent);
  String get updateInstalling;
  String get updateRestarting;
  String updateAvailable(String version, String size);
  String updateNotes(String version);
  String lastCheckedLabel(String ago);
  String get updateIntro;
  String get updateDownloadAndInstall;

  // ---------------------------------------------------------------- 时间
  String get justNow;
  String minutesAgo(int minutes);
  String hoursAgo(int hours);
  String daysAgo(int days);

  // ---------------------------------------------------------------- 窗口 / 托盘
  String get trayShow;
  String get trayHide;
  String get trayRefresh;
  String get traySettings;
  String get trayQuit;

  // ---------------------------------------------------------------- 错误与提示
  String get errorReadAccounts;
  String get errorOfflineLocalCache;
  String get errorUnauthorized;

  /// 账号凭证失效时应用顶部那条横幅（点一下去重新登录）。
  String get authExpiredBanner;

  /// 上面那条横幅右侧的动作词。
  String get authExpiredAction;
  String get errorForbidden;
  String get errorNotFound;
  String get errorConflict;
  String get errorBadRequest;
  String get errorServerRejected;
  String get errorBadPayload;
  String get errorCert;
  String get errorTimeout;
  String errorNetwork(String baseUrl);
  String errorRequestFailed(String detail);

  /// 服务器 / 网关层面的 5xx（502 Bad Gateway、503、504 等）。
  String errorServerUnavailable(int status);
  String errorServerDetail(String detail);
  String get loginNeedServer;
  String get loginFieldsRequired;
  String get loginAuthTimeout;
  String loginOpenBrowserFailed(String url);
  String loginSaveFailed(Object error);
  String loginConnectFailed(Object error);
  String loginSavedButFailed(Object error);
  String get loginNotNextcloud;
  String get loginIncompleteFlow;
  String get loginAuthFailed;
  String get loginMissingLoginV2;
  String get loginNeedsNoAuth;
  String get updateNotFromApp;
  String get updateParentNotWritable;
  String get updateNoMacAsset;
  String get updateNoAppInPackage;
  String get updateBadReleaseInfo;
  String get updateNoRelease;
  String get updateChecksumMismatch;
  String get updateDragToApplications;
  String updateFailed(Object error);
  String updateCheckFailed(Object error);
  String get errorNotLoggedIn;
  String get errorNeedsNetwork;
  String get errorSavedLocally;
  String get errorCommentQueued;
  String errorDeleteAttachment(Object error);
  String get errorCommentRequiresNetwork;
  String dataTooNew(String from, int supported);
  String get close;

  /// 右上角通知折叠成一条时的文案：「还有 2 条通知」。
  String noticesMore(int count);

  /// 折叠面板顶部：全部收起。
  String get noticesCollapse;

  // ---------------------------------------------------------------- 补充
  String get ok;
  String get collapse;
  String get manageAccounts;
  String get tapToConnect;
  String get accountAndSettings;

  /// 窄屏底部标签栏第一个入口：今天（跨看板、按到期归组）。
  String get tabToday;

  /// 底部标签栏的「看板」。
  String get tabBoard;

  /// 窄屏底部标签栏第二个入口：账号与设置。
  String get tabMe;

  /// 手机上点看板标题弹出的底部层标题。
  String get switchBoard;

  /// 看板切换层里的搜索框占位。
  String get searchBoards;

  /// 卡片操作层里的「移到其他列」。
  String get moveToAnotherStack;

  /// 手机连续新建卡片时的一句确认：「已新建 3 张」。
  String cardsCreated(int count);
  String get newStack;
  String get newStackEllipsis;
  String get noStacks;
  String get noStacksHint;
  String get noCards;
  String get boardLoadFailed;
  String get boardMenu;
  String get stackMenu;
  String get add;
  String get addCard;
  String get editCard;
  String get archiveStackCards;
  String get renameStack;
  String get renameStackEllipsis;
  String get renameBoardEllipsis;
  String get boardColorEllipsis;
  String get boardColor;
  String get deleteBoardEllipsis;
  String get deleteStackEllipsis;
  String get loginWaitingTitle;
  String get loginReopen;
  String get loginManualTitle;
  String get loginAppPassword;
  String get loginConnectWithPassword;
  String get loginFillServerHint;

  // ---------------------------------------------------------------- 补充 2
  String get currentTag;
  String get switchAccount;
  String get removeAccount;
  String get donateSection;
  String get donateDetail;
  String get donateThanks;
  String get donateHint;
  String get donateSave;
  String get donatesaving;
  String get donateSaved;
  String donateSaveFailed(String error);
  String get donateFooter;
  String get aboutSection;
  String get updateFailedPlain;
  String get updateAllVersions;
  String get updateNoNotes;
  String get updateNothingChecked;
  String get authWaitingCompact;
  String get authorizeWithBrowser;
  String get reopen;

  // ---------------------------------------------------------------- 补充 3
  String get cardSheetTitle;
  String commentsHeader(int count);
  String get pendingBadge;
  String get reply;
  String get deleteComment;
  String get refreshActivity;
  String get loading;
  String get me;
  String get openCardInWeb;
  String get removeAttachment;

  // ---------------------------------------------------------------- 补充 4
  String windowTitle(String board, int count);

  // ---------------------------------------------------------------- 补充 5
  String queueOp(String area, String method);
  String migratedPrefs(int count);
  String get migratedBoardCache;

  // ---------------------------------------------------------------- 未能同步
  String unsyncedCount(int count);

  /// 队里还没发出去的改动：联网后会自动重试，不需要用户做什么。
  String queuedCount(int count);
  String get unsyncedHint;
  String get unsyncedRetry;
  String get unsyncedDiscard;
  String get unsyncedDiscardAll;
  String get unsyncedEmpty;

  // -------------------------------------------------------- 同步状态详情
  String get syncDetailsTitle;
  String get syncDetailsSubtitle;
  String get syncStatusTitle;
  String syncOverviewPending(int count);
  String syncOverviewFailed(int count);
  String syncOverviewBoth(int pending, int failed);
  String get syncOverviewDone;
  String get syncSectionQueued;
  String get syncSectionFailed;
  String get syncQueuedHint;
  String syncAttempts(int count);
  String syncEnqueuedAgo(String ago);
  String get syncWaitingNetwork;
  String get syncQueuedWaiting;
  String get syncRetryNow;
  String get syncQueueNoDiscard;
  String get syncQueueEmpty;
  String get syncReauth;

  /// 把动作泛称和对象名拼成「更新卡片「X」」。
  String opTitled(String action, String title);

  /// 在已带对象名的描述后补目标，如「移动卡片「X」到「Y」」。
  String opToTarget(String label, String target);
  String get opMoveCard;

  // ---------------------------------------------------------------- 补充 6
  String get updateGitHubUnreachable;
  String updateCheckHttp(int status);
  String get updateBadFeed;
  String get updateDownloadFailed;
  String get updateMountFailed;
  String get updateUnpackFailed;
  String get updateReplaceFailed;

  // ---------------------------------------------------------------- 补充 7（语言）
  String get languageSection;
  String get languageHint;
  String get languageSystem;
  String get languageEnglish;
  String get languageChinese;

  // ---------------------------------------------------------------- 补充 8

  // ---------------------------------------------------------------- 补充 9（我的）
  String get versionLabel;
  String get serverVersionLoading;
  String get serverVersionUnknown;
  String get repoLabel;
  String get licenseLabel;
  String get thirdPartyLabel;
  String thirdPartyCount(int count);
  String get thirdPartyIntro;
  String get openRepo;
  String get licenseLocalHint;
  String get noLicenseText;

  // ---------------------------------------------------------------- 补充 10（桌面导航）
  /// 视图选择器的说明文字（看板 / 到期 / 时间线）。
  String get viewLabel;

  /// 侧栏展开/收起按钮的提示。
  String get sidebarCollapse;
  String get sidebarExpand;

  /// 侧栏账号菜单里删除当前账号。
  String get deleteActiveAccount;

  /// 时间线的显示密度（列宽）。
  String get timelineZoom;
  String get timelineZoomCompact;
  String get timelineZoomNormal;
  String get timelineZoomWide;

  /// 甘特条上的期限提示：还剩 / 已经拖了几天。
  String daysLeft(int days);
  String daysOverdue(int days);

  // ---------------------------------------------------------------- 补充 11（Markdown 编辑器）
  String get mdBold;
  String get mdItalic;
  String get mdUnderline;
  String get mdHeadingMenu;
  String mdHeading(int level);
  String get mdTodo;
  String get mdBullet;
  String get mdOrdered;
  String get mdListMenu;
  String get mdLink;
  String get mdMore;
  String get mdWrite;
  String get mdPreview;
  String get mdEmptyPreview;

  // ---------------------------------------------------------------- 锁屏
  String get lockTitle;
  String get lockWhyStartup;
  String lockWhyIdle(int minutes);
  String get lockWhyManual;
  String get lockWhyAccountChanged;
  String get lockPasswordHint;
  String get lockUnlock;
  String lockUnlockIn(int seconds);
  String lockWrongPassword(int remaining);
  String lockCoolingDown(int seconds);
  String get lockTooManyAttempts;
  String get lockBiometricDefault;
  String get lockBiometricTouchId;
  String get lockBiometricHello;
  String get lockBiometricFingerprint;
  String get lockForgot;
  String get lockUseAccountPassword;
  String get lockAccountDialogTitle;
  String get lockAccountDialogNote;
  String get lockAccountLabel;
  String get lockAccountPasswordHint;
  String get lockAccountRejected;
  String get lockAccountOffline;
  String get lockNoPasswordSet;

  // ---------------------------------------------------------------- 设置 · 安全
  String get securitySection;
  String get securitySectionHint;
  String get lockRowTitle;
  String get lockRowHint;
  String get lockPasswordRow;
  String get lockPasswordSet;
  String get lockPasswordNotSet;
  String get lockBiometricRow;
  String get lockBiometricRowHintTouch;
  String get lockBiometricRowHintGeneric;
  String get lockBiometricUnavailable;
  String get lockAutoLockRow;
  String lockMinutes(int minutes);
  String get lockNever;
  String get lockNow;
  String get lockNeedPasswordFirst;
  String get lockSetPasswordTitle;
  String get lockSetPasswordSubtitle;
  String get lockChangePasswordTitle;
  String get lockCurrentPassword;
  String get lockNewPassword;
  String get lockRepeatPassword;
  String get lockPasswordMismatch;
  String get lockPasswordTooShort;
  String lockStrength(int level);
  String get lockPasswordNote;
  String get lockPasswordForgetHint;
  String get lockPasswordWrongCurrent;

  // ------------------------------------------------------- 账号 · 个人资料
  String get accountSection;
  String get accountSectionHint;
  String get profileTitle;
  String get profileReadonlyMeta;
  String get profileRowOnlineStatus;
  String get profileRowStatusMessage;
  String get profileRowAvatar;
  String get profileRowAvatarChange;
  String get profileRowManageAccounts;
  String get presenceOnline;
  String get presenceOnlineHint;
  String get presenceAway;
  String get presenceAwayHint;
  String get presenceDnd;
  String get presenceDndHint;
  String get presenceInvisible;
  String get presenceInvisibleHint;
  String get presenceOffline;

  // ------------------------------------------------------- 状态消息弹窗
  String get userStatusTitle;
  String get userStatusSubtitle;
  String get statusMessageLabel;
  String get statusMessageHint;
  String get statusMessageClear;
  String get statusKeepLabel;
  String get statusKeepForever;
  String get statusKeep30m;
  String get statusKeep1h;
  String get statusKeep4h;
  String get statusKeepToday;
  String get statusSaved;
  String get statusSaveFailed;

  // ------------------------------------------------------- 个人资料字段
  String get profileGroupAbout;
  String get profileFieldDisplayName;
  String get profileFieldEmail;
  String get profileFieldPhone;
  String get profileFieldAddress;
  String get profileFieldWebsite;
  String get profileFieldTwitter;
  String get profileFieldBluesky;
  String get profileFieldFediverse;
  String get profileFieldOrganisation;
  String get profileFieldRole;
  String get profileFieldHeadline;
  String get profileFieldBiography;
  String get profileFieldPronouns;
  String get profileGroupAccount;
  String get profileFieldGroups;
  String get profileFieldLanguage;
  String get profileFieldLastLogin;
  String get profileGroupStorage;
  String get profileQuotaUsed;
  String get profileQuotaUnlimited;
  String get profileEditOnServer;
  String get profileLockNote;
  String get profileEmpty;
  String get errorProfileLoad;
  String get profileAdminTag;

  // ------------------------------------------------------- 头像
  String get avatarDialogTitle;
  String get avatarDialogSubtitle;
  String get avatarPick;
  String get avatarRestore;
  String get avatarUpload;
  String get avatarFormatHint;
  String get avatarUploaded;
  String get avatarRestored;
  String get avatarPickFirst;
  String get avatarTooLarge;
  String get avatarSessionRejected;

  // ============================================================ 番茄钟
  String get pomoEntry;
  String get pomoTitle;
  String get pomoPhaseFocus;
  String get pomoPhaseShort;
  String get pomoPhaseLong;
  String get pomoHintFocusRunning;
  String get pomoHintFocusPaused;
  String get pomoHintBreakRunning;
  String get pomoHintBreakPaused;
  String get pomoHintReady;
  String pomoCompletedPercent(int percent);
  String pomoCycleProgress(int index, int total);
  String get pomoStart;
  String get pomoPause;
  String get pomoResume;
  String get pomoSkip;
  String get pomoReset;
  String get pomoStop;
  String get pomoTodayCount;
  String get pomoTodayFocus;
  String get pomoTodayTasks;
  String get pomoPickCard;
  String get pomoNoLinkedCard;
  String get pomoUnlinkCard;
  String get pomoSearchCardHint;
  String get pomoNoCardFound;
  String pomoCardSubtitle(String board, String stack);
  String get pomoStats;
  String get pomoRangeWeek;
  String get pomoRangeMonth;
  String get pomoRangeAll;
  String get pomoStatCount;
  String get pomoStatDuration;
  String get pomoStatDailyAvg;
  String get pomoStatStreak;
  String get pomoTaskRanking;
  String get pomoNoStats;
  String get pomoUnlinkedTask;
  String get pomoCsvExport;
  String get pomoSettingsTitle;
  String get pomoSectionDuration;
  String get pomoSetFocus;
  String get pomoSetShort;
  String get pomoSetLong;
  String get pomoSetLongEvery;
  String get pomoSectionAuto;
  String get pomoAutoBreak;
  String get pomoAutoFocus;
  String get pomoEndNotify;
  String get pomoSectionRecords;
  String get pomoSyncToggle;
  String get pomoSyncSubtitle;
  String get pomoSyncDir;
  String get pomoSyncNow;
  String get pomoSyncing;
  String get pomoSyncNever;
  String pomoLastSync(String time, int count);
  String pomoSyncFailed(String error);
  String get pomoExportCsv;
  String get pomoClearLocal;
  String get pomoClearConfirmTitle;
  String get pomoClearConfirmBody;
  String get pomoCleared;
  String get pomoSyncDirPick;
  String get pomoTrayIdle;
  String get pomoTrayStartFocus;
  String get pomoTrayPause;
  String get pomoTrayResume;
  String get pomoTraySkip;
  String get pomoTrayStop;
  String get pomoTrayOpen;
  String get pomoNotifyFocusDoneTitle;
  String get pomoNotifyFocusDoneBody;
  String get pomoNotifyBreakDoneTitle;
  String get pomoNotifyBreakDoneBody;
  String get pomoMiniBreak;
  String get pomoMiniPaused;
  String get pomoCsvSaved;
  String get pomoCsvEmpty;
  String get pomoCsvColStart;
  String get pomoCsvColEnd;
  String get pomoCsvColKind;
  String get pomoCsvColPlanned;
  String get pomoCsvColActual;
  String get pomoCsvColStatus;
  String get pomoCsvColIndex;
  String get pomoCsvColBoard;
  String get pomoCsvColStack;
  String get pomoCsvColCard;
  String get pomoEnableTitle;
  String get pomoEnableSubtitle;
  String get pomoFolderTitle;
  String get pomoFolderSelectHere;
  String get pomoFolderNew;
  String get pomoFolderNewHint;
  String get pomoFolderEmpty;
  String get pomoFolderRoot;
  String get pomoFolderManual;
  String get pomoFolderResetDefault;
  String get pomoFolderLoadFailed;
  String get pomoFolderCreateFailed;
}
