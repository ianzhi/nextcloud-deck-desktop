// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/app_identity.dart';
import 'package:flutter_nc_deck/src/i18n/deck_strings.dart';

/// English copy. Missing things fall back to English by convention,
/// so this file is the reference implementation.
class EnStrings extends DeckStrings {
  const EnStrings();

  @override
  String get cancel => 'Cancel';
  @override
  String get save => 'Save';
  @override
  String get delete => 'Delete';
  @override
  String get archive => 'Archive';
  @override
  String get edit => 'Edit';
  @override
  String get retry => 'Retry';
  @override
  String get refresh => 'Refresh';
  @override
  String get none => 'None';
  @override
  String get untitled => '(untitled)';
  @override
  String get cardMenu => 'Card actions';
  @override
  String get openInWeb => 'Open in web';

  @override
  String get loginTitle => 'Connect your Nextcloud';
  @override
  String get loginSubtitle =>
      'Sign in once. Boards, cards and comments stay in this app afterwards, in sync with the web and mobile clients.';
  @override
  String get loginServerHint => 'https://cloud.example.com';
  @override
  String get loginUserHint => 'Username (Nextcloud login name)';
  @override
  String get loginInBrowser => 'Sign in with browser';
  @override
  String get loginManualToggle =>
      'Already have an app password? Enter it manually';
  @override
  String get loginWaitingAuth =>
      'Click "Grant access" in the browser. This window jumps to your boards once you approve. If no browser opened, click "Open again".';
  @override
  String get loginBrowserNote =>
      'Passwords are entered on the Nextcloud website; the app only stores the app password the server issues.';
  @override
  String get loginFooterNote =>
      'No server address yet? Fill in the field at the top.';

  @override
  String get boards => 'Boards';
  @override
  String get boardsEmpty => 'No boards yet';
  @override
  String get boardsEmptyHint =>
      'Use + at the top right, or create one on the web.';
  @override
  String get newBoard => 'New board';
  @override
  String get newBoardHint => 'Board name, press Enter to create';
  @override
  String get refreshBoards => 'Refresh board list';
  @override
  String get notConnected => 'Not connected';
  @override
  String get selectBoard => 'Select a board';
  @override
  String get selectBoardHint =>
      'Your Nextcloud Deck boards are listed on the left.';
  @override
  String get renameBoard => 'Rename board';
  @override
  String get openBoardInWeb => 'Open board on the web';

  @override
  String columnsAndCards(int stacks, int cards) =>
      '$stacks ${stacks == 1 ? 'column' : 'columns'} · $cards ${cards == 1 ? 'card' : 'cards'}';
  @override
  String get offlineShowingCache => 'Offline · showing local cache';

  @override
  String serverUnavailableShowingCache(int? status) => status == null
      ? 'Server unavailable · showing local cache'
      : 'Server unavailable ($status) · showing local cache';
  @override
  String lastSync(String ago) => 'Synced $ago';
  @override
  String get syncNow => 'Sync now';

  @override
  String get forceSync => 'Force sync';

  @override
  String get syncSection => 'Sync';

  @override
  String get syncHint =>
      'Push local changes first, then pull boards and the open board from the server.';

  @override
  String get syncNever => 'Not synced yet';

  @override
  String get syncing => 'Syncing…';
  @override
  String pendingSync(int count) => '$count pending';
  @override
  String get addCardHint => 'Card title, press Enter to add';
  @override
  String get stackNameHint => 'Column name, e.g. "To do"';
  @override
  String get collapseComposer => 'Collapse (Esc)';
  @override
  String moveToStack(String stack) => 'Move to "$stack"';
  @override
  String deleteBoardTitle(String board) => 'Delete board "$board"?';
  @override
  String get deleteBoardDetail =>
      'The board moves to the server trash and can be restored later from "Board trash" in the sidebar.';
  @override
  String deleteStackTitle(String stack) => 'Delete column "$stack"?';
  @override
  String get deleteStackDetail =>
      'The cards in this column are deleted too. This cannot be undone.';
  @override
  String deleteCardTitle(String card) => 'Delete card "$card"?';
  @override
  String get deleteCardDetail =>
      'This cannot be undone. Use "Archive" if you only want to hide it.';
  @override
  String archiveStackTitle(String stack) => 'Archive all cards in "$stack"?';
  @override
  String get archiveStackDetail =>
      'The column stays; its cards leave the board (still visible on the web as archived).';
  @override
  String get archived => 'Archived';
  @override
  String get archivedBoards => 'Archived boards';
  @override
  String get archivedCards => 'Archived cards';
  @override
  String get deleteBoard => 'Delete board';
  @override
  String get archivedCardsEmpty => 'No archived cards in this board.';
  @override
  String archivedStacksHeader(int count) => 'Archived columns ($count)';
  @override
  String get archivedStacksHint =>
      'Archived columns stay off the board, their cards are kept.';
  @override
  String archivedStackCards(int count) => '$count cards';
  @override
  String get restoreStack => 'Restore column';
  @override
  String get restore => 'Restore';
  @override
  String get boardTrash => 'Board trash';
  @override
  String get boardTrashDetail => 'Restorable';
  @override
  String get boardTrashEmpty => 'Trash is empty';
  @override
  String restoredBoard(String title) => 'Restored “$title”';
  @override
  String get boardTrashEmptyHint =>
      'Deleted boards stay here for a while and can be restored.';
  @override
  String deletedAt(String when) => 'Deleted $when';
  @override
  String dueReminderBody(String board, String stack) => '$board · $stack';
  @override
  String get remindersSection => 'Due reminders';
  @override
  String get serverNotificationsEnabled => 'Server notifications';
  @override
  String get notifications => 'Notifications';
  @override
  String get notificationsEmpty => 'Nothing yet';
  @override
  String get notificationsEmptyDetail =>
      'Due cards, assignments and comments land here, so you can still look them up after swiping the system banner away.';
  @override
  String get markAllRead => 'Mark all read';
  @override
  String get notificationsOffHint =>
      'Server notifications are off in Me → Notifications. Turn them on to start syncing.';
  @override
  String get notificationProcessing => 'Working…';
  @override
  String notificationActionFailed(String error) => 'Action failed: $error';
  @override
  String notificationPending(int count) =>
      count == 1 ? '1 item waits on you' : '$count items wait on you';
  @override
  String get notificationOpenInBrowser => 'Open in browser';
  @override
  String get notificationHandled => 'Handled';
  @override
  String notificationHandledAt(String when) => 'Handled · $when';
  @override
  String get deleteNotification => 'Delete notification';
  @override
  String updateNoticeTitle(String version) => 'Version $version is available';
  @override
  String get updateNoticeBody =>
      'Open Settings to download and restart — nothing you are doing is affected.';
  @override
  String get newBoardDialogHint =>
      'Name, colour and due reminders in one go; the board opens right away and stays editable in its settings.';
  @override
  String get boardNameLabel => 'Name';
  @override
  String get boardNameFieldHint => 'e.g. Product research';
  @override
  String get boardNameHint => 'Required · up to 100 characters';
  @override
  String get notifyDueHint =>
      'Reminders come from the server and follow the master switch in Me → Notifications.';
  @override
  String get boardColorLabel => 'Colour';
  @override
  String get boardColorHint => 'Used for the sidebar dot and the board header.';
  @override
  String get boardCreateNote => 'Opens right after creating';
  @override
  String get createBoardAction => 'Create';
  @override
  String get activityLoadMore => 'Load earlier activity';
  @override
  String get activityAllLoaded => 'That is the earliest activity';
  @override
  String get notificationToday => 'Today';
  @override
  String get notificationYesterday => 'Yesterday';
  @override
  String get serverNotificationsHint =>
      'Card due dates, assignments and comments, pushed by your server. Real-time with Notify Push, otherwise checked every minute or so.';
  @override
  String get remindersHint =>
      'Local notifications on the due date. Cards with a date only fire at 9:00 that day.';
  @override
  String get remindersEnabled => 'Enable due reminders';
  @override
  String get remindersDenied =>
      'Notification permission is off; enable it in system settings.';
  @override
  String get remindersUnsupported =>
      'Local reminders are not available on this platform yet (Windows notification plugin is still pending). Server notifications still arrive, and due dates remain visible in the Due view.';
  @override
  String get notificationSettings => 'Notifications';

  @override
  String unreadCommentsBadge(int count) => '$count new';
  @override
  String get unreadCommentsTitle => 'Unread comments';
  @override
  String unreadCommentsDetail(int count) => '$count unread';
  @override
  String get unreadCommentsEmpty => 'No unread comments.';
  @override
  String get notificationSettingsHint =>
      'Reminders, unread badges and icon badges live here; system banners go through the platform notification centre.';
  @override
  String get systemNotificationsSection => 'System notifications';
  @override
  String get inAppBadgesSection => 'Unread indicators';
  @override
  String get inAppBadgesHint =>
      'How unread counts show up in the sidebar and title bars.';
  @override
  String get badgeStyleNumber => 'Number';
  @override
  String get badgeStyleDot => 'Dot';
  @override
  String get badgeStyleNone => 'None';
  @override
  String get appIconBadgeLabel => 'App icon badge';
  @override
  String get appIconBadgeHint =>
      'Show the unread count on the Dock icon. Turning this off does not stop notifications.';
  @override
  String get appIconBadgeUnsupported =>
      'The platform gives no reliable badge API, so the launcher decides.';
  @override
  String get notificationsPermissionHint =>
      'Notification permission belongs to the system: without it no banner or reminder appears, and only system settings can change that.';
  @override
  String get openSystemSettings => 'System settings';
  @override
  String get systemSettingsFailed =>
      'Could not open system settings; open Notifications manually.';
  @override
  String get searchTitle => 'Search cards';
  @override
  String get viewColumns => 'Board';
  @override
  String get viewDue => 'Due';
  @override
  String get viewTimeline => 'Timeline';
  @override
  String get filter => 'Filter';
  @override
  String get filterLabels => 'Labels';
  @override
  String get filterAssignees => 'Assignees';
  @override
  String get filterClear => 'Clear filters';
  @override
  String get filterTitle => 'Filter cards';
  @override
  String get filterClearAll => 'Clear all';
  @override
  String get filterDue => 'Due';
  @override
  String get filterDueAny => 'Any';
  @override
  String get filterDueOverdue => 'Overdue';
  @override
  String get filterDueToday => 'Today';
  @override
  String get filterDueThisWeek => 'This week';
  @override
  String get filterDueNone => 'No date';
  @override
  String get filterAssigneeMe => 'Me';
  @override
  String get filterAssigneeNone => 'Unassigned';
  @override
  String get filterAssigneeOthers => 'Others';
  @override
  String get filterOther => 'Other';
  @override
  String get filterHideCompleted => 'Hide completed';
  @override
  String get filterUnreadOnly => 'Only unread comments';
  @override
  String get filterCollapse => 'Done';
  @override
  String get filterEmptyColumn => 'Filtered out of this column';
  @override
  String filterMatch(int hit, int total) => 'Matching $hit / $total cards';

  // --- Saved views ---
  @override
  String get savedViewsTitle => 'Saved views';
  @override
  String get savedViewsEntry => 'Views';
  @override
  String get savedViewsEmpty =>
      'No saved views yet. Set filters and a view mode, then save it below.';
  @override
  String get saveCurrentView => 'Save current filters as a view';
  @override
  String get saveView => 'Save view';
  @override
  String get saveViewAs => 'Save as new view';
  @override
  String get updateView => 'Update view';
  @override
  String get exitView => 'Exit';
  @override
  String get renameView => 'Rename';
  @override
  String get deleteView => 'Delete view';
  @override
  String deleteViewConfirm(String name) =>
      'Delete the saved view "$name"? No cards will be deleted.';
  @override
  String get viewNameHint => 'View name, e.g. Urgent this week';
  @override
  String get viewNameRequired => 'Please enter a name';
  @override
  String get viewModeLabel => 'View mode';
  @override
  String get viewModified => 'Modified';
  @override
  String get savedViewLocalNote =>
      'Saved on this device only; not synced to the server.';
  @override
  String get viewSavedToast => 'View saved';
  @override
  String get viewUpdatedToast => 'View updated';
  @override
  String get viewDeletedToast => 'View deleted';
  @override
  String viewInvalidLabels(int count) =>
      '$count label(s) no longer exist and were removed from this view.';
  @override
  String get moveToAnotherStack => 'Move to another column';
  @override
  String cardsCreated(int count) =>
      count == 1 ? '1 card created' : '$count cards created';
  @override
  String filterShowing(int hit, int total) => 'Showing $hit / $total';

  @override
  String get dueOverdue => 'Overdue';
  @override
  String get dueToday => 'Today';
  @override
  String get dueTomorrow => 'Tomorrow';
  @override
  String get dueThisWeek => 'This week';
  @override
  String get dueLater => 'Later';
  @override
  String get dueNoDate => 'No due date';
  @override
  String get dueEmpty => 'No cards match the filters.';
  @override
  String get timelineEmpty => 'Nothing has a due date yet.';
  @override
  String get timelineUnscheduled => 'No due date';
  @override
  String get timelineToday => 'Today';
  @override
  String get timelineOverdueLane => 'Overdue';
  @override
  @override
  @override
  String get searchHint => 'Search titles and descriptions';
  @override
  String get searchEmptyHint => 'Type a keyword; matches are grouped by board.';
  @override
  String get searchNoResults => 'No matching cards.';
  @override
  String get searchHintDetail =>
      'Searches locally cached boards only — sync once for cards created elsewhere.';

  @override
  String get paletteHint => 'Search cards, boards, or commands';
  @override
  String get paletteRecent => 'Recent';
  @override
  String get paletteClearRecent => 'Clear';
  @override
  String get paletteGroupCards => 'Cards';
  @override
  String get paletteGroupBoards => 'Boards';
  @override
  String get paletteGroupCommands => 'Pages';
  @override
  String get paletteNoResults => 'No matches';
  @override
  String get paletteSyntaxTitle => 'Search syntax';
  @override
  String get paletteCommentTag => 'comment';
  @override
  String paletteBoardCards(int count) =>
      '$count active card${count == 1 ? '' : 's'}';
  @override
  String get paletteFooterHint => '↑↓ select · Enter open · Esc close';
  @override
  String get paletteLocalOnly => 'Searches content cached on this device only';
  @override
  String get paletteIndexTitle => 'Search index';
  @override
  String get paletteIndexSubtitle =>
      'Rebuild the local index of card text, comments, and labels';
  @override
  String get paletteRebuild => 'Rebuild';
  @override
  String get paletteRebuilding => 'Rebuilding…';
  @override
  String paletteRebuildDone(int count) => 'Indexed $count cards';
  @override
  String get paletteIndexCompat =>
      'Full-text index is unavailable on this system; using slower compatible search.';

  @override
  String get chipDone => 'Done';
  @override
  String get chipToday => 'Today';
  @override
  String doneAt(String when) => 'Completed $when';
  @override
  String get myDay => 'My Day';
  @override
  String get myDayAssigned => 'Assigned to me';
  @override
  String get myDayEmpty => 'Nothing on you today';
  @override
  @override
  String get myDayEmptyHint =>
      'Cards due today, overdue, or assigned to you show up here.';
  @override
  String myDaySummary(int overdue, int today) => overdue == 0 && today == 0
      ? 'Nothing due today'
      : '$overdue overdue, $today due today';
  @override
  String get markDone => 'Mark as done';
  @override
  String get markUndone => 'Mark as not done';

  @override
  String get tabDetails => 'Details';
  @override
  String tabAttachments(int count) => count > 0 ? 'Files $count' : 'Files';
  @override
  String tabComments(int count) => count > 0 ? 'Comments $count' : 'Comments';
  @override
  String get tabActivity => 'Activity';
  @override
  String get cardTitleHint => 'Card title';
  @override
  String get descriptionHint => 'Description (Markdown, same as the web)';
  @override
  String get stackField => 'Column';
  @override
  String get dueField => 'Due';
  @override
  String get notSet => 'Not set';
  @override
  String get pickDate => 'Pick';
  @override
  String get clearDate => 'Clear';
  @override
  String get colorField => 'Color';
  @override
  String get labelsField => 'Labels';
  @override
  String get noLabelsInBoard =>
      'This board has no labels yet. Create them on the web.';
  @override
  String get boardSettings => 'Board settings';
  @override
  String get boardSettingsEllipsis => 'Board settings…';
  @override
  String get labelsSection => 'Labels';
  @override
  String get newLabel => 'New label';
  @override
  String get editLabel => 'Edit label';
  @override
  String get labelNameHint => 'Label name';
  @override
  String get labelColorHint => 'Color, e.g. FF7A66';
  @override
  String deleteLabelTitle(String title) => 'Delete label “$title”?';
  @override
  String get deleteLabelDetail =>
      'The label is removed from every card and cannot be restored.';
  @override
  String get membersSection => 'Members and permissions';
  @override
  String get addMember => 'Add member';
  @override
  String get memberSearchHint => 'Search users, groups or circles';
  @override
  String get permissionEdit => 'Can edit';
  @override
  String get permissionShare => 'Can reshare';
  @override
  String get permissionManage => 'Can manage';
  @override
  String get noMembersInBoard => 'No members besides the owner yet.';

  // 板级设置（config）
  @override
  String get boardReminderSection => 'Reminders & calendar';
  @override
  String get boardReminderHint =>
      'Applies to this board only, saved right away.';
  @override
  String get notifyDueLabel => 'Due reminders';
  @override
  String get notifyDueOff => 'Off';
  @override
  String get notifyDueAssigned => 'Only cards assigned to me';
  @override
  String get notifyDueAll => 'All cards on this board';
  @override
  String get boardCalendarLabel => 'Sync to calendar';
  @override
  String get boardCalendarHint =>
      'Cards show up as tasks in your calendar when this is on.';
  @override
  String get shareeUser => 'User';
  @override
  String get shareeGroup => 'Group';
  @override
  String get shareeCircle => 'Circle';
  @override
  String get memberOwner => 'Owner';
  @override
  String removeMemberTitle(String name) => 'Remove “$name”?';
  @override
  String get removeMemberDetail => 'They will lose access to this board.';
  @override
  String get memberNoResult => 'No matching users or groups.';
  @override
  String get statusField => 'Status';
  @override
  String get statusOpen => 'Open';
  @override
  String get statusDone => 'Done';
  @override
  String get deleteCardConfirm => 'This cannot be undone.';
  @override
  String get archiveCardAction => 'Archive';
  @override
  String removeAttachmentTitle(String file) => 'Remove attachment "$file"?';
  @override
  String get removeAttachmentDetail =>
      'This only detaches the file from the card; the file stays on your cloud.';
  @override
  String get attachmentShowDeleted => 'Show deleted';
  @override
  String get attachmentHideDeleted => 'Hide deleted';
  @override
  String get attachmentDeletedTag => 'Deleted';
  @override
  String get restoreAttachment => 'Restore attachment';
  @override
  String get attachmentsEmpty => 'No attachments on this card yet.';
  @override
  String get commentsEmpty => 'No comments yet.';
  @override
  String get activityEmpty => 'No activity recorded yet.';
  @override
  String get activityNeedsNetwork => 'Activity needs a network connection';
  @override
  String activityError(Object error) => 'Could not load activity ($error)';
  @override
  String attachmentsError(Object error) => 'Could not read attachments: $error';
  @override
  String commentReply(String name) => 'Replying to @$name';
  @override
  String get commentHint => 'Write a comment…';
  @override
  String get commentSend => 'Send';
  @override
  String get commentSending => 'Sending…';
  @override
  String get deleteCommentTitle => 'Delete this comment?';
  @override
  String get deleteCommentDetail => 'This cannot be undone.';
  @override
  String get deleteCommentPendingDetail =>
      'This comment has not been sent yet; deleting it will not sync it.';
  @override
  String get commentEdit => 'Edit';
  @override
  String get commentEditTitle => 'Edit comment';
  @override
  String get commentSave => 'Save';
  @override
  String get commentsLoadMore => 'Load earlier comments';
  @override
  String errorCommentTooLong(int max) =>
      'Comment is too long, keep it under $max characters.';
  @override
  String attachmentLabel(int id) => 'File #$id';
  @override
  String attachmentSaved(String path) => 'Saved to $path';
  @override
  String attachmentSaveHint(String size) =>
      'This type cannot be previewed in the app ($size). Save it and open it '
      'with another app.';
  @override
  String get addAttachmentTitle => 'Add attachment';
  @override
  String get uploadFromDeviceHint =>
      'Upload a file from this device; the server keeps a copy';
  @override
  String get uploadFromCloudHint =>
      'Reference a file already in Files, no extra copy is made';

  @override
  String get uploadAttachment => 'Upload file';
  @override
  String get uploadFromDevice => 'Choose from this device';
  @override
  String get uploadFromCloud => 'Choose from Files';
  @override
  String get filesPickTitle => 'Files';
  @override
  String get filesRoot => 'Files';
  @override
  String get filesEmptyFolder => 'This folder is empty';
  @override
  String get filesUnreadable => 'Could not read the Files response';
  @override
  String get filesForbidden =>
      'No permission to read Files; the app password must allow file access';
  @override
  String get filesNotFound => 'That path does not exist in Files';
  @override
  String filesFailed(String detail) => 'Reading Files failed: $detail';
  @override
  String get filesShareHint =>
      'The file is shared onto the card; the original stays in Files and is not copied.';
  @override
  String get filesShareFailed => 'Could not attach that file to the card';
  @override
  String sharedAttachment(String name) => 'Attached “$name”';
  @override
  String get uploadNeedsSyncedCard =>
      'This card is not on the server yet; sync it before uploading files';
  @override
  String uploadedAttachment(String name) => 'Uploaded $name';

  @override
  String get assigneesField => 'Assigned to';
  @override
  String get addAssignee => 'Add';
  @override
  String get noAssignees => 'Nobody assigned yet';
  @override
  String get noParticipants =>
      'No other board members yet; share the board with people on the web first';
  @override
  String assigneesLoadFailed(String detail) =>
      'Could not load members: $detail';
  @override
  String removeAssignee(String name) => 'Unassign $name';

  @override
  String get selectCards => 'Select';
  @override
  String selectedCount(int count) => '$count selected';
  @override
  String get archiveSelected => 'Archive';
  @override
  String get deleteSelected => 'Delete';
  @override
  String get clearSelection => 'Clear selection';
  @override
  String get archiveSelectedDone => 'Archived the selected cards';
  @override
  String get selectAllBoard => 'Select all';
  @override
  String get batchHintClick => 'click to toggle';
  @override
  String get batchHintRange => 'click for range';
  @override
  String get batchHintAll => 'select all';
  @override
  String get batchMove => 'Move';
  @override
  String get batchAddLabels => 'Add labels';
  @override
  String get batchRemoveLabels => 'Remove labels';
  @override
  String get batchDue => 'Due';
  @override
  String batchMoveTitle(int count) => 'Move $count cards to';
  @override
  String batchMoveSameHint(int count) =>
      '$count already in the target column and will be skipped.';
  @override
  String batchLabelsTitle(int count) => 'Edit labels · $count cards';
  @override
  String get batchTabAdd => 'Add';
  @override
  String get batchTabRemove => 'Remove';
  @override
  String batchApply(int count) => 'Apply to $count';
  @override
  String get batchAddLabelsHint =>
      'Selected labels are merged into each card; existing labels are kept.';
  @override
  String get batchRemoveLabelsHint =>
      'Selected labels are removed from each card; cards without them are unchanged.';
  @override
  String batchDueTitle(int count) => 'Set due date · $count cards';
  @override
  String batchProgress(int done, int total) => '$done / $total';
  @override
  String get batchResultTitle => 'Done';
  @override
  String batchSuccess(int count) => '$count succeeded';
  @override
  String batchSkipped(int count) => '$count skipped (no change needed)';
  @override
  String batchFailed(int count) => '$count failed. You can retry them.';
  @override
  String retryFailed(int count) => 'Retry failed only ($count)';
  @override
  String get batchArchiveLargeDetail =>
      'You selected many cards. Archive them all? You can find them in the board trash.';

  @override
  String get settings => 'Settings';
  @override
  String get accounts => 'Accounts';
  @override
  String get settingsIntro =>
      'You can sign in to several Nextcloud servers or users, switch with one click, and each account remembers the board it had open.';
  @override
  String get backToBoard => 'Back to board';
  @override
  String get back => 'Back';
  @override
  String get addAccount => 'Add account';
  @override
  String get addAccountDetail =>
      'Connect another Nextcloud server. Switch between accounts from the sidebar account menu.';
  @override
  String get newAccount => 'New account';
  @override
  String get saveAndConnect => 'Save and connect';

  // --- Local-only spaces ---
  @override
  String get localBadge => 'Stored on this device only';
  @override
  String get localSpacesGroup => 'On this device';
  @override
  String get serverAccountsGroup => 'Server accounts';
  @override
  String get createLocalSpace => 'New local space';
  @override
  String get localSpaceEntry => 'Use locally without a server';
  @override
  String get localSpaceEntrySub =>
      'No sign-in needed. Boards and cards stay on this device.';
  @override
  String get localSpaceNameLabel => 'Space name';
  @override
  String get localSpaceNameHint => 'e.g. Personal, Job hunt, Move';
  @override
  String get localSpaceNameRequired => 'Please enter a name';
  @override
  String get localSpaceDefaultName => 'My space';
  @override
  String get localSpaceCreateIntro =>
      'Boards, lists, cards and labels are stored only on this device and never connect to a server. You can upload them to your own Nextcloud later.';
  @override
  String get localSpaceDeleteDetail =>
      'This permanently deletes all boards, lists and cards of this space from this device. This cannot be undone and does not affect any server.';
  @override
  String localSpaceDeleteTitle(String name) => 'Delete space "$name"?';
  @override
  String get localSpaceRename => 'Rename space';

  @override
  String get authorizeInBrowser => 'Authorize in browser';
  @override
  String get alreadyHavePassword => 'Already have an app password? Fill it in';
  @override
  String get themeSection => 'Appearance';
  @override
  String get themeSystem => 'System';
  @override
  String get themeLight => 'Light';
  @override
  String get themeDark => 'Dark';
  @override
  String get themeHint => 'System follows the light/dark setting of your OS.';
  @override
  String get feedbackChannel => 'GitHub Issues';
  @override
  String get feedbackSection => 'Feedback';
  @override
  String get feedbackIntro =>
      'Write it down — submitting opens a new GitHub issue with the title and body filled in. Only version, platform and language are attached, never your server address, account or board contents.';
  @override
  String get feedbackHint => 'What went wrong, or what would you like to see';
  @override
  String get feedbackSubmit => 'Open on GitHub';
  @override
  String get feedbackCopy => 'Copy text';
  @override
  String get feedbackCopied => 'Copied — paste it anywhere';
  @override
  String get feedbackNeedsGithub =>
      'Submitting needs a GitHub account. No account? Copy the text instead.';
  @override
  String get feedbackLaunchFailed =>
      'Could not open the browser — try "Copy text" instead';
  @override
  String get feedbackExisting => 'See existing feedback';
  @override
  String get accentSection => 'Accent colour';
  @override
  String get accentHint =>
      'Used for buttons, links and selected states. Light or dark is still set by the theme above.';
  @override
  String get accentBlue => 'Blue';
  @override
  String get accentTeal => 'Teal';
  @override
  String get accentGreen => 'Green';
  @override
  String get accentAmber => 'Amber';
  @override
  String get accentPurple => 'Purple';
  @override
  String get accentPink => 'Pink';
  @override
  String get textSizeSection => 'Text size';
  @override
  String get textSizeSystem => 'System';
  @override
  String get textSizeSmall => 'Small';
  @override
  String get textSizeStandard => 'Standard';
  @override
  String get textSizeLarge => 'Large';
  @override
  String get textSizeXLarge => 'Extra large';
  @override
  String get textSizeHint =>
      'Follows the system text size by default; pick a step here to override it.';
  @override
  String get contentWidthSection => 'Content width';

  @override
  String get settingsGroupAppearance => 'Theme and color';

  @override
  String get settingsGroupLanguage => 'Interface language';

  @override
  @override
  String get settingsGroupSync => 'Local first, sync when online';

  @override
  String get settingsGroupFeedback => 'Straight to the developer';

  @override
  String get settingsGroupNotifications => 'Reminders and push';

  // --- Logs ---
  @override
  String get logSection => 'Logs';
  @override
  String get settingsGroupLog => 'Send them along when something breaks';
  @override
  String get logEnabledLabel => 'Record logs';
  @override
  String get logEnabledHint =>
      'Requests, sync, calendar and errors; turning it off stops writing, existing files stay';
  @override
  String get logRetentionLabel => 'Keep for';
  @override
  String get logRetentionHint => 'Anything older is deleted on the next write';
  @override
  String get logRetentionTitle => 'Keep for';
  @override
  String logDays(int days) => days == 1 ? '1 day' : '$days days';
  @override
  String get logKeep1Hint => 'Today only, smallest footprint';
  @override
  String get logKeep3Hint => 'Short-term troubleshooting';
  @override
  String get logKeep7Hint => 'Default: covers a week of anomalies';
  @override
  String get logKeep30Hint => 'Long-term evidence, pair with a bigger cap';
  @override
  String get logMaxLabel => 'Size cap';
  @override
  String get logMaxHint => 'Oldest files go first, so it never fills the disk';
  @override
  String get logMaxTitle => 'Size cap';
  @override
  String logMegabytes(int megabytes) => '$megabytes MB';
  @override
  String get logCap2Hint => 'Only the most recent bit';
  @override
  String get logCap10Hint => 'Default: hard to reach in normal use';
  @override
  String get logCap50Hint => 'For deep troubleshooting, uses more space';
  @override
  String get logViewLabel => 'View logs';
  @override
  String get logViewHint => 'Filter by level, search, follow the tail';
  @override
  String get logClearLabel => 'Clear logs';
  @override
  String get logClearHint => 'Deletes all logs; settings and cache stay';
  @override
  String get logClearTitle => 'Clear logs';
  @override
  String get logClearConfirm =>
      'All log files will be deleted. Exported copies are untouched.';
  @override
  String get logClearAction => 'Clear';
  @override
  String get logCleared => 'Logs cleared';
  @override
  String logStatsLabel(int count, String size) => '$count lines · $size';
  @override
  String get logViewerTitle => 'Logs';
  @override
  String logViewerSubtitle(int days, int count) =>
      'Last ${days == 1 ? 'day' : '$days days'} · $count lines';
  @override
  String get logFilterAll => 'All';
  @override
  String get logFilterWarn => 'Warnings';
  @override
  String get logFilterError => 'Errors';
  @override
  String get logFollow => 'Follow';
  @override
  String get logFollowOff => 'Paused';
  @override
  String get logSearchHint => 'Search path, status code or keyword';
  @override
  String get logEmpty => 'No logs yet';
  @override
  String get logLoadMore => 'Load earlier entries';
  @override
  String get logEarliest => 'That is the oldest entry';
  @override
  String get logEmptyDetail =>
      'Come back after using the app a bit, or check that recording is on.';
  @override
  String get logExportTooltip => 'Export logs';
  @override
  String logExported(String path) => 'Exported to $path';
  @override
  String get logExportFailed => 'Export failed: log folder unavailable';
  @override
  String get logClearTooltip => 'Clear logs';
  @override
  String logFooter(int days, int megabytes, String size) =>
      'Keep $days d · cap $megabytes MB · now $size';
  @override
  String logLocation(String path) => 'At $path';

  // --- In-app notices ---
  @override
  String inAppNoticeMany(int count) => '$count new notifications';
  @override
  String inAppDueTitle(int count) =>
      count == 1 ? '1 card due today' : '$count cards due today';
  @override
  String get inAppDueBody => 'Open My Day to see them';

  // --- 系统日历 ---
  @override
  String get calendarSection => 'Calendar';
  @override
  String get settingsGroupCalendar => 'Due dates in your calendar';
  @override
  String get calendarSyncLabel => 'Sync to system calendar';
  @override
  String get calendarSyncHint =>
      'Two-way: due dates go into your calendar, and date changes or deletions in the calendar come back to the card';
  @override
  String get calendarUnsupported =>
      'Writing to the system calendar is not supported on this platform';
  @override
  String get calendarDenied => 'No calendar permission, cannot sync';
  @override
  String get calendarTargetLabel => 'Calendar to write into';
  @override
  String get calendarTargetHint =>
      "Defaults to the app's own Deck Desktop calendar";
  @override
  String get calendarTargetDefault => 'Deck Desktop';
  @override
  String get calendarPickTitle => 'Choose a calendar';
  @override
  String get calendarSyncNow => 'Sync now';
  @override
  String get calendarSynced => 'Calendar synced';

  @override
  String get settingsRowTheme => 'Theme';

  @override
  String get settingsContentWidthRowHint =>
      'Row width of list pages (notifications, trash, my day)';

  @override
  String get settingsRowLanguage => 'Language';
  @override
  String get contentWidthHint =>
      'How wide list pages (notifications, board trash, my day) lay out. A fixed width is easier to read; full width fits more per row.';
  @override
  String get contentWidthFixed => 'Fixed';
  @override
  String get contentWidthFull => 'Full';
  @override
  String removeAccountTitle(String label) => 'Remove account $label?';
  @override
  String get removeAccountDetail =>
      'This only removes it from this client. Data on Nextcloud is untouched; you can sign in again when needed.';

  @override
  String get accountLocalTag => 'On device';
  @override
  String get accountReconnectTag => 'Sign-in needed';
  @override
  String accountPendingChanges(int count) =>
      count == 1 ? '$count change waiting to sync' : '$count changes waiting to sync';
  @override
  String get accountKeptOfflineHint =>
      'Data stays on this device and syncs again after you sign back in';
  @override
  String get logoutKeepData => 'Sign out and keep local data…';
  @override
  String get logoutKeepTitle => 'Sign out and keep local data?';
  @override
  String get logoutKeepDetail =>
      'The saved password will be removed from this device and the connection closed. Boards, cards, labels, settings and unsent changes stay on this device; signing back into the same account resumes sync automatically.';
  @override
  String logoutKeepPending(int count) =>
      '$count change(s) are waiting to sync. They stay in the queue, and new edits made while signed out are queued too.';
  @override
  String get logoutKeepConfirm => 'Sign out and keep';
  @override
  String get removeAccountAndData => 'Remove account and local data…';
  @override
  String get deleteLocalSpaceMenu => 'Delete local space…';
  @override
  String get logoutKeptToast => 'Signed out; data kept on this device';

  @override
  String get keychainUnavailable => 'keychain unavailable';
  @override
  String get manuallyInstallHint =>
      'Drag Deck Desktop into Applications, then try again.';
  @override
  String get updateSection => 'Updates';
  @override
  String get updateCheck => 'Check for updates';
  @override
  String get updateChecking => 'Checking…';
  @override
  String get updateLatest => 'You are on the latest version';
  @override
  String get updateDownloading => 'Downloading';
  @override
  String updateInstallPercent(int percent) => 'Downloading $percent%';
  @override
  String get updateInstalling => 'Installing, the app will restart…';
  @override
  String get updateRestarting => 'Installing, the app will restart…';
  @override
  String updateAvailable(String version, String size) =>
      'New version $version ($size)';
  @override
  String updateNotes(String version) => 'What changed in v$version';
  @override
  String lastCheckedLabel(String ago) => 'Last checked: $ago';
  @override
  String get updateIntro =>
      'Updates download the dmg from GitHub Releases, verify its sha256, then replace this app and restart.';
  @override
  String get updateDownloadAndInstall => 'Download and install';

  @override
  String get justNow => 'just now';
  @override
  String minutesAgo(int minutes) => '$minutes min ago';
  @override
  String hoursAgo(int hours) => '$hours h ago';
  @override
  String daysAgo(int days) => '$days d ago';

  @override
  String get trayShow => 'Show window';
  @override
  String get trayHide => 'Hide';
  @override
  String get trayRefresh => 'Refresh';
  @override
  String get traySettings => 'Settings…';
  @override
  String get trayQuit => 'Quit Deck';

  @override
  String get errorReadAccounts => 'Could not read local accounts';
  @override
  String get errorOfflineLocalCache =>
      'Cannot reach the server, using local cache.';
  @override
  String get errorUnauthorized =>
      'Authentication failed. Sign in again in Settings.';
  @override
  String get authExpiredBanner =>
      'This account is signed out. Tap here to sign in again.';
  @override
  String get authExpiredAction => 'Sign in again';
  @override
  String get errorForbidden => 'You are not allowed to do that.';
  @override
  String get errorNotFound => 'The object does not exist or was deleted (404).';
  @override
  String get errorConflict =>
      'The card changed elsewhere. Refreshed; please try again.';
  @override
  String get errorBadRequest => 'Invalid request parameters (400).';
  @override
  String get errorServerRejected => 'The server rejected the request.';
  @override
  String get errorBadPayload =>
      'Unexpected response format (expected an object).';
  @override
  String get errorCert => 'HTTPS certificate verification failed.';
  @override
  String get errorTimeout => 'Connection timed out';
  @override
  String errorNetwork(String baseUrl) =>
      'Cannot reach $baseUrl. Check the address, network or reverse proxy.';
  @override
  String errorRequestFailed(String detail) => 'Request failed: $detail';

  @override
  String errorServerUnavailable(int status) =>
      'The server is unavailable right now ($status). Try again in a moment; '
      'if it keeps failing, the server or its gateway needs attention.';
  @override
  String errorServerDetail(String detail) => 'Server rejected: $detail';
  @override
  String get loginNeedServer =>
      'Enter a server address first, e.g. https://cloud.example.com';
  @override
  String get loginFieldsRequired =>
      'Server address, username and app password are all required.';
  @override
  String get loginAuthTimeout =>
      'Authorization timed out. Click "Sign in with browser" again.';
  @override
  String loginOpenBrowserFailed(String url) =>
      'Could not open the browser. Visit this address manually: $url';
  @override
  String loginSaveFailed(Object error) => 'Could not save: $error';
  @override
  String loginConnectFailed(Object error) =>
      'Could not connect to the server: $error';
  @override
  String loginSavedButFailed(Object error) =>
      'Signed in but the account was not saved: $error';
  @override
  String get loginNotNextcloud =>
      'That address did not return a login flow. Make sure it is Nextcloud 16 or newer.';
  @override
  String get loginIncompleteFlow =>
      'The login flow response was incomplete. Check the address points at the Nextcloud root.';
  @override
  String get loginAuthFailed => 'Authorization failed. Please try again.';
  @override
  String get loginMissingLoginV2 =>
      'The login flow endpoint was not found (/index.php/login/v2). Make sure Nextcloud is 16 or newer.';
  @override
  String get loginNeedsNoAuth =>
      'The server asked for authentication on an endpoint that should not need it — check whether a gateway is intercepting the address.';
  @override
  String get updateNotFromApp =>
      'Not started from an .app bundle, cannot self-update.';
  @override
  String get updateParentNotWritable =>
      'This copy is not writable, cannot self-update.';
  @override
  String get updateNoMacAsset => 'No macOS package was found in this release.';
  @override
  String get updateNoAppInPackage => 'The package does not contain the app.';
  @override
  String get updateBadReleaseInfo => 'Unrecognized release metadata.';
  @override
  String get updateNoRelease => 'No release published yet (404).';
  @override
  String get updateChecksumMismatch =>
      'Checksum mismatch (sha256), package deleted.';
  @override
  String get updateDragToApplications =>
      'Drag Deck Desktop into Applications, then try again.';
  @override
  String updateFailed(Object error) => 'Update failed: $error';
  @override
  String updateCheckFailed(Object error) => 'Update check failed: $error';
  @override
  String get errorNotLoggedIn => 'Not signed in, cannot change that.';
  @override
  String get errorNeedsNetwork => 'This action needs a network connection.';
  @override
  String get errorSavedLocally => 'Saved locally, will sync when back online.';
  @override
  String get errorCommentQueued =>
      'Comment saved locally, will be sent when back online.';
  @override
  String errorDeleteAttachment(Object error) =>
      'Could not delete attachment: $error';
  @override
  String get errorCommentRequiresNetwork =>
      'Comments need a network connection.';
  @override
  String dataTooNew(String from, int supported) =>
      'Local data comes from a newer version (v$from, this build supports v$supported) and is opened read-only.';
  @override
  String get close => 'Close';

  @override
  String noticesMore(int count) =>
      count == 1 ? '1 more notification' : '$count more notifications';

  @override
  String get noticesCollapse => 'Collapse';

  // ---------------------------------------------------------------- 补充
  @override
  String get ok => 'OK';
  @override
  String get collapse => 'Hide';
  @override
  String get manageAccounts => 'Manage accounts…';
  @override
  String get tapToConnect => 'Tap to connect';
  @override
  String get accountAndSettings => 'Account & settings';

  @override
  @override
  String get tabToday => 'Today';
  @override
  String get tabBoard => 'Boards';
  @override
  String get tabMe => 'Me';
  @override
  String get switchBoard => 'Switch board';
  @override
  String get searchBoards => 'Search boards';
  @override
  String get newStack => 'New column';
  @override
  String get newStackEllipsis => 'New column…';
  @override
  String get noStacks => 'This board has no columns yet';
  @override
  String get noStacksHint => 'A column in Deck is a Stack.';
  @override
  String get noCards => 'No cards';
  @override
  String get boardLoadFailed => 'Could not open board';
  @override
  String get boardMenu => 'Board actions';
  @override
  String get stackMenu => 'Column actions';
  @override
  String get add => 'Add';
  @override
  String get addCard => 'Add card';
  @override
  String get editCard => 'Edit card';
  @override
  String get archiveStackCards => 'Archive all cards';
  @override
  String get renameStack => 'Rename column';
  @override
  String get renameStackEllipsis => 'Rename column…';
  @override
  String get renameBoardEllipsis => 'Rename board…';
  @override
  String get boardColorEllipsis => 'Color…';
  @override
  String get boardColor => 'Board color';
  @override
  String get deleteBoardEllipsis => 'Delete board…';
  @override
  String get deleteStackEllipsis => 'Delete column…';
  @override
  String get loginWaitingTitle => 'Approve in the browser';
  @override
  String get loginReopen => 'Reopen approval page';
  @override
  String get loginManualTitle => 'Enter manually';
  @override
  String get loginAppPassword => 'App password';
  @override
  String get loginConnectWithPassword => 'Connect with this password';
  @override
  String get loginFillServerHint =>
      'No server address yet? Fill it in the field at the top.';

  // ---------------------------------------------------------------- 补充 2
  @override
  String get currentTag => 'Current';
  @override
  String get switchAccount => 'Switch';
  @override
  String get removeAccount => 'Remove account';
  @override
  String get donateSection => 'Buy me a coffee';
  @override
  String get donateDetail => 'Support development';
  @override
  String get donateThanks => 'If this app helps you, buy me a coffee';
  @override
  String get donateHint =>
      'Scan the code with your phone. Any amount is appreciated.';
  @override
  String get donateSave => 'Save the code';
  @override
  String get donatesaving => 'Saving…';
  @override
  String get donateSaved => 'Saved';
  @override
  String donateSaveFailed(String error) => 'Could not save: $error';
  @override
  String get donateFooter =>
      'Purely optional. It unlocks nothing and changes nothing in the app.';
  @override
  String get aboutSection => 'About';
  @override
  String get updateFailedPlain => 'Update failed.';
  @override
  String get updateAllVersions => 'All releases';
  @override
  String get updateNoNotes => '(No release notes for this version)';
  @override
  String get updateNothingChecked => 'Not checked yet';
  @override
  String get authWaitingCompact => 'Waiting for you to approve in the browser…';
  @override
  String get authorizeWithBrowser => 'Authorize in browser';
  @override
  String get reopen => 'Reopen';

  // ---------------------------------------------------------------- 补充 3
  @override
  String get cardSheetTitle => 'Card';
  @override
  String commentsHeader(int count) => 'Comments ($count)';
  @override
  String get pendingBadge => 'Pending sync';
  @override
  String get reply => 'Reply';
  @override
  String get deleteComment => 'Delete comment';
  @override
  String get refreshActivity => 'Refresh activity';
  @override
  String get loading => 'Loading…';
  @override
  String get me => 'Me';
  @override
  String get openCardInWeb => 'Open this card on the web';
  @override
  String get removeAttachment => 'Remove attachment';
  // ---------------------------------------------------------------- 补充 4
  @override
  String windowTitle(String board, int count) =>
      '$appName · $board · $count cards';

  // ---------------------------------------------------------------- 补充 5
  @override
  String queueOp(String area, String method) {
    final verb = switch (method) {
      'POST' => 'Create',
      'PUT' => 'Update',
      'DELETE' => 'Delete',
      _ => method,
    };
    return switch (area) {
      'comments' => method == 'POST' ? 'Post comment' : 'Comment action',
      'cards' => '$verb card',
      'stacks' => '$verb column',
      'boards' => '$verb board',
      _ => '$method ${area.isEmpty ? 'request' : area}',
    };
  }

  @override
  String migratedPrefs(int count) => 'Preferences ($count items)';
  @override
  String get migratedBoardCache => 'Board cache';

  @override
  String unsyncedCount(int count) =>
      count == 1 ? '1 change did not sync' : '$count changes did not sync';
  @override
  String queuedCount(int count) => count == 1
      ? '1 change is queued and will retry when online'
      : '$count changes are queued and will retry when online';
  @override
  String get unsyncedHint =>
      'The server rejected these changes (usually the same card was edited '
      'elsewhere or already deleted). Retry to push your copy, or discard to '
      'keep what the server has.';
  @override
  String get unsyncedRetry => 'Retry';
  @override
  String get unsyncedDiscard => 'Discard';
  @override
  String get unsyncedDiscardAll => 'Discard all';
  @override
  String get unsyncedEmpty => 'Nothing left to resolve';

  // -------------------------------------------------------- 同步状态详情
  @override
  String get syncDetailsTitle => 'Sync details';
  @override
  String get syncDetailsSubtitle =>
      'Changes are saved on this device and sent in order when online. '
      'No usage data is uploaded.';
  @override
  String get syncStatusTitle => 'Sync status';
  @override
  String syncOverviewPending(int count) =>
      count == 1 ? '1 change pending' : '$count changes pending';
  @override
  String syncOverviewFailed(int count) =>
      count == 1 ? '1 needs attention' : '$count need attention';
  @override
  String syncOverviewBoth(int pending, int failed) =>
      '$pending pending · $failed need attention';
  @override
  String get syncOverviewDone => 'All changes are in sync';
  @override
  String get syncSectionQueued => 'Pending';
  @override
  String get syncSectionFailed => 'Needs attention';
  @override
  String get syncQueuedHint => 'Sent in queue order with automatic backoff';
  @override
  String syncAttempts(int count) => 'Tried $count times';
  @override
  String syncEnqueuedAgo(String ago) => 'Queued $ago';
  @override
  String get syncWaitingNetwork => 'Waiting for network';
  @override
  String get syncQueuedWaiting => 'Queued';
  @override
  String get syncRetryNow => 'Retry now';
  @override
  String get syncQueueNoDiscard =>
      'Pending changes can’t be discarded here: the server hasn’t rejected '
      'them yet, and discarding would lose unsent edits. Rejected moves appear '
      'under “Needs attention”, where you can retry or discard them.';
  @override
  String get syncQueueEmpty => 'No pending changes';
  @override
  String get syncReauth => 'Sign in again';
  @override
  String opTitled(String action, String title) => '$action “$title”';
  @override
  String opToTarget(String label, String target) => '$label to “$target”';
  @override
  String get opMoveCard => 'Move card';

  // ---------------------------------------------------------------- 补充 6
  @override
  String get updateGitHubUnreachable => 'Cannot reach GitHub';
  @override
  String updateCheckHttp(int status) => 'Update check failed (HTTP $status).';
  @override
  String get updateBadFeed => 'Unrecognized release metadata.';
  @override
  String get updateDownloadFailed => 'Download failed';
  @override
  String get updateMountFailed => 'Could not open the package';
  @override
  String get updateUnpackFailed => 'Could not unpack the app';
  @override
  String get updateReplaceFailed => 'Could not start the replace script';

  // ---------------------------------------------------------------- 补充 7（语言）
  @override
  String get languageSection => 'Language';
  @override
  String get languageHint =>
      'Follows the system language by default; other languages fall back to English.';
  @override
  String get languageSystem => 'Follow system';
  @override
  String get languageEnglish => 'English';
  @override
  String get languageChinese => '中文';

  // ---------------------------------------------------------------- 补充 8
  @override
  String get versionLabel => 'Version';
  @override
  String get serverVersionLoading => 'Checking…';
  @override
  String get serverVersionUnknown => 'Not available';
  @override
  String get repoLabel => 'Repository';
  @override
  String get licenseLabel => 'License';
  @override
  String get thirdPartyLabel => 'Third-party packages';
  @override
  String thirdPartyCount(int count) =>
      count == 1 ? '1 package' : '$count packages';
  @override
  String get thirdPartyIntro =>
      'Only the production dependencies listed directly in pubspec, not the ones pulled in '
      'indirectly. Their license texts are bundled, so they read fine offline.';
  @override
  String get openRepo => 'Open repository';
  @override
  String get licenseLocalHint =>
      'License texts are bundled; no network needed.';
  @override
  String get noLicenseText => 'This package ships no license text.';
  @override
  @override
  String get viewLabel => 'View';
  @override
  String get sidebarCollapse => 'Collapse sidebar';
  @override
  String get sidebarExpand => 'Expand sidebar';
  @override
  String get deleteActiveAccount => 'Remove this account';
  @override
  String get timelineZoom => 'Timeline density';
  @override
  String get timelineZoomCompact => 'Compact';
  @override
  String get timelineZoomNormal => 'Normal';
  @override
  String get timelineZoomWide => 'Wide';
  @override
  String daysLeft(int days) => '$days d left';
  @override
  String daysOverdue(int days) => '$days d late';
  // ---------------------------------------------------------------- 补充 11（Markdown 编辑器）
  @override
  String get mdBold => 'Bold';
  @override
  String get mdItalic => 'Italic';
  @override
  String get mdUnderline => 'Underline';
  @override
  String get mdHeadingMenu => 'Heading level';
  @override
  String mdHeading(int level) => 'Heading $level';
  @override
  String get mdTodo => 'To-do';
  @override
  String get mdBullet => 'Bulleted list';
  @override
  String get mdOrdered => 'Numbered list';
  @override
  String get mdListMenu => 'List';
  @override
  String get mdLink => 'Link';
  @override
  String get mdMore => 'More formatting';
  @override
  String get mdWrite => 'Write';
  @override
  String get mdPreview => 'Preview';
  @override
  String get mdEmptyPreview => 'Nothing here yet.';

  // ---------------------------------------------------------------- Lock screen
  @override
  String get lockTitle => 'Locked';
  @override
  String get lockWhyStartup => 'Locked for this launch';
  @override
  String lockWhyIdle(int minutes) =>
      'Locked automatically after $minutes minutes idle';
  @override
  String get lockWhyManual => 'Locked manually';
  @override
  String get lockWhyAccountChanged => 'Account switched, lock again';
  @override
  String get lockPasswordHint => 'Enter unlock password';
  @override
  String get lockUnlock => 'Unlock';
  @override
  String lockUnlockIn(int seconds) => 'Unlock (${seconds}s)';
  @override
  String lockWrongPassword(int remaining) =>
      'Wrong password · $remaining attempts left';
  @override
  String lockCoolingDown(int seconds) => 'Try again in $seconds s';
  @override
  String get lockTooManyAttempts => 'Too many attempts · cooling down';
  @override
  String get lockBiometricDefault => 'Unlock with biometrics';
  @override
  String get lockBiometricTouchId => 'Unlock with Touch ID';
  @override
  String get lockBiometricHello => 'Unlock with Windows Hello';
  @override
  String get lockBiometricFingerprint => 'Unlock with fingerprint';
  @override
  String get lockForgot => 'Forgot it?';
  @override
  String get lockUseAccountPassword => 'Unlock with Nextcloud account';
  @override
  String get lockAccountDialogTitle => 'Unlock with account password';
  @override
  String get lockAccountDialogNote =>
      'Use this account\'s app password or login password. Credentials stored on this device are checked offline first; the server is only asked if they do not match.';
  @override
  String get lockAccountLabel => 'Account';
  @override
  String get lockAccountPasswordHint => 'App password or login password';
  @override
  String get lockAccountRejected => 'Wrong account or password';
  @override
  String get lockAccountOffline =>
      'Cannot reach the server to verify, use the lock password instead';
  @override
  String get lockNoPasswordSet => 'No unlock password set';

  // ---------------------------------------------------------------- Settings · Security
  @override
  String get securitySection => 'Security';
  @override
  String get securitySectionHint => 'Lock screen and how to unlock';
  @override
  String get lockRowTitle => 'Lock screen';
  @override
  String get lockRowHint => 'Require unlock at launch and after idle';
  @override
  String get lockPasswordRow => 'Unlock password';
  @override
  String get lockPasswordSet => 'Set';
  @override
  String get lockPasswordNotSet => 'Not set';
  @override
  String get lockBiometricRow => 'Biometrics';
  @override
  String get lockBiometricRowHintTouch => 'Touch ID instead of password';
  @override
  String get lockBiometricRowHintGeneric => 'Biometrics instead of password';
  @override
  String get lockBiometricUnavailable =>
      'No biometrics available on this device';
  @override
  String get lockAutoLockRow => 'Auto lock';
  @override
  String lockMinutes(int minutes) => '$minutes min';
  @override
  String get lockNever => 'Never (lock at launch only)';
  @override
  String get lockNow => 'Lock now';
  @override
  String get lockNeedPasswordFirst => 'Set an unlock password first';
  @override
  String get lockSetPasswordTitle => 'Set unlock password';
  @override
  String get lockSetPasswordSubtitle =>
      'Only used to unlock this app, stored locally';
  @override
  String get lockChangePasswordTitle => 'Change unlock password';
  @override
  String get lockCurrentPassword => 'Current password';
  @override
  String get lockNewPassword => 'New password';
  @override
  String get lockRepeatPassword => 'Repeat it';
  @override
  String get lockPasswordMismatch => 'The two entries do not match';
  @override
  String get lockPasswordTooShort => 'At least 6 characters';
  @override
  String lockStrength(int level) =>
      level <= 0 ? 'Weak' : (level == 1 ? 'Fair' : 'Strong');
  @override
  String get lockPasswordNote =>
      'Used only to unlock this app. Never uploaded, never part of account login.';
  @override
  String get lockPasswordForgetHint =>
      'If you forget it, unlock with your Nextcloud account password.';
  @override
  String get lockPasswordWrongCurrent => 'Current password is wrong';

  @override
  String get accountSection => 'Account';
  @override
  String get accountSectionHint =>
      'Name, avatar and status all live on the server';
  @override
  String get profileTitle => 'Profile';
  @override
  String get profileReadonlyMeta => 'Read-only · from the server';
  @override
  String get profileRowOnlineStatus => 'Availability';
  @override
  String get profileRowStatusMessage => 'Status message';
  @override
  String get profileRowAvatar => 'Avatar';
  @override
  String get profileRowAvatarChange => 'Change…';
  @override
  String get profileRowManageAccounts => 'Manage accounts';
  @override
  String get presenceOnline => 'Online';
  @override
  String get presenceOnlineHint => 'Notifications arrive as usual';
  @override
  String get presenceAway => 'Away';
  @override
  String get presenceAwayHint => 'Stepped out for a moment';
  @override
  String get presenceDnd => 'Do not disturb';
  @override
  String get presenceDndHint => 'Mute incoming message alerts';
  @override
  String get presenceInvisible => 'Invisible';
  @override
  String get presenceInvisibleHint =>
      'Shows as offline, still receives notifications';
  @override
  String get presenceOffline => 'Offline';

  @override
  String get userStatusTitle => 'Availability';
  @override
  String get userStatusSubtitle =>
      'This is what others see next to your avatar in shares';
  @override
  String get statusMessageLabel => 'Status message';
  @override
  String get statusMessageHint => 'What are you up to?';
  @override
  String get statusMessageClear => 'Clear';
  @override
  String get statusKeepLabel => 'Keep for';
  @override
  String get statusKeepForever => 'Always show';
  @override
  String get statusKeep30m => 'Clear in 30 minutes';
  @override
  String get statusKeep1h => 'Clear in 1 hour';
  @override
  String get statusKeep4h => 'Clear in 4 hours';
  @override
  String get statusKeepToday => 'Clear at end of day';
  @override
  String get statusSaved => 'Status updated';
  @override
  String get statusSaveFailed => 'Could not save the status';

  @override
  String get profileGroupAbout => 'Profile';
  @override
  String get profileFieldDisplayName => 'Display name';
  @override
  String get profileFieldEmail => 'Email';
  @override
  String get profileFieldPhone => 'Phone';
  @override
  String get profileFieldAddress => 'Address';
  @override
  String get profileFieldWebsite => 'Website';
  @override
  String get profileFieldTwitter => 'Twitter';
  @override
  String get profileFieldBluesky => 'Bluesky';
  @override
  String get profileFieldFediverse => 'Fediverse';
  @override
  String get profileFieldOrganisation => 'Organisation';
  @override
  String get profileFieldRole => 'Role';
  @override
  String get profileFieldHeadline => 'Headline';
  @override
  String get profileFieldBiography => 'About';
  @override
  String get profileFieldPronouns => 'Pronouns';
  @override
  String get profileGroupAccount => 'Account';
  @override
  String get profileFieldGroups => 'Groups';
  @override
  String get profileFieldLanguage => 'Language / time zone';
  @override
  String get profileFieldLastLogin => 'Last login';
  @override
  String get profileGroupStorage => 'Storage';
  @override
  String get profileQuotaUsed => 'used';
  @override
  String get profileQuotaUnlimited => 'No quota limit';
  @override
  String get profileEditOnServer => 'Edit on server';
  @override
  String get profileLockNote =>
      'These fields cannot be edited here: Nextcloud requires a password confirmation on the web (an app password does not count). Status and avatar are not affected and can be changed on the previous page.';
  @override
  String get profileEmpty => 'The server returned no profile fields';
  @override
  String get errorProfileLoad => "Couldn't load profile";
  @override
  String get profileAdminTag => 'Admin';

  @override
  String get avatarDialogTitle => 'Change avatar';
  @override
  String get avatarDialogSubtitle =>
      'The avatar is stored on your server; this just uploads the picture';
  @override
  String get avatarPick => 'Choose image…';
  @override
  String get avatarRestore => 'Use default';
  @override
  String get avatarUpload => 'Upload';
  @override
  String get avatarFormatHint =>
      'PNG / JPG · 512×512 suggested · cropped to a square';
  @override
  String get avatarUploaded => 'Avatar updated';
  @override
  String get avatarRestored => 'Default avatar restored';
  @override
  String get avatarPickFirst => 'Pick an image first';
  @override
  String get avatarTooLarge => 'Image must be under 2 MB';
  @override
  String get avatarSessionRejected =>
      'The server did not accept this upload; you may need to sign in again';

  // ============================================================ Pomodoro
  @override
  String get pomoEntry => 'Focus';
  @override
  String get pomoTitle => 'Pomodoro';
  @override
  String get pomoPhaseFocus => 'Focus';
  @override
  String get pomoPhaseShort => 'Short break';
  @override
  String get pomoPhaseLong => 'Long break';
  @override
  String get pomoHintFocusRunning => 'Focusing · stay undistracted';
  @override
  String get pomoHintFocusPaused => 'Paused';
  @override
  String get pomoHintBreakRunning => 'Take a break';
  @override
  String get pomoHintBreakPaused => 'Break paused';
  @override
  String get pomoHintReady => 'Ready when you are';
  @override
  String pomoCompletedPercent(int percent) => '$percent% done';
  @override
  String pomoCycleProgress(int index, int total) => 'Pomodoro $index of $total';
  @override
  String get pomoStart => 'Start';
  @override
  String get pomoPause => 'Pause';
  @override
  String get pomoResume => 'Resume';
  @override
  String get pomoSkip => 'Skip';
  @override
  String get pomoReset => 'Reset';
  @override
  String get pomoStop => 'Stop';
  @override
  String get pomoTodayCount => 'Pomodoros';
  @override
  String get pomoTodayFocus => 'Focus time';
  @override
  String get pomoTodayTasks => 'Linked tasks';
  @override
  String get pomoPickCard => 'Link a card';
  @override
  String get pomoNoLinkedCard => 'No linked card';
  @override
  String get pomoUnlinkCard => 'Remove link';
  @override
  String get pomoSearchCardHint => 'Search card titles';
  @override
  String get pomoNoCardFound => 'No matching cards';
  @override
  String pomoCardSubtitle(String board, String stack) => '$board / $stack';
  @override
  String get pomoStats => 'Stats';
  @override
  String get pomoRangeWeek => 'Week';
  @override
  String get pomoRangeMonth => 'Month';
  @override
  String get pomoRangeAll => 'All';
  @override
  String get pomoStatCount => 'Pomodoros';
  @override
  String get pomoStatDuration => 'Focus time';
  @override
  String get pomoStatDailyAvg => 'Avg min/day';
  @override
  String get pomoStatStreak => 'Day streak';
  @override
  String get pomoTaskRanking => 'By task';
  @override
  String get pomoNoStats => 'No completed pomodoros in this period';
  @override
  String get pomoUnlinkedTask => 'No linked card';
  @override
  String get pomoCsvExport => 'Export CSV';
  @override
  String get pomoSettingsTitle => 'Pomodoro settings';
  @override
  String get pomoSectionDuration => 'Durations (minutes)';
  @override
  String get pomoSetFocus => 'Focus';
  @override
  String get pomoSetShort => 'Short break';
  @override
  String get pomoSetLong => 'Long break';
  @override
  String get pomoSetLongEvery => 'Long break every N pomodoros';
  @override
  String get pomoSectionAuto => 'Automation & alerts';
  @override
  String get pomoAutoBreak => 'Auto-start breaks';
  @override
  String get pomoAutoFocus => 'Auto-start focus after breaks';
  @override
  String get pomoEndNotify => 'Notification and sound at the end';
  @override
  String get pomoSectionRecords => 'Records & sync';
  @override
  String get pomoSyncToggle => 'Sync to Nextcloud';
  @override
  String get pomoSyncSubtitle =>
      'Save focus records as files in your own cloud';
  @override
  String get pomoSyncDir => 'Sync folder';
  @override
  String get pomoSyncNow => 'Sync now';
  @override
  String get pomoSyncing => 'Syncing…';
  @override
  String get pomoSyncNever => 'Not synced yet';
  @override
  String pomoLastSync(String time, int count) =>
      'Last sync $time · $count records backed up';
  @override
  String pomoSyncFailed(String error) => 'Sync failed: $error';
  @override
  String get pomoExportCsv => 'Export as CSV';
  @override
  String get pomoClearLocal => 'Clear on-device records';
  @override
  String get pomoClearConfirmTitle => 'Clear local focus history?';
  @override
  String get pomoClearConfirmBody =>
      'This only removes statistics on this device. Files already synced to your cloud are not deleted.';
  @override
  String get pomoCleared => 'Local records cleared';
  @override
  String get pomoSyncDirPick => 'Choose sync folder';
  @override
  String get pomoTrayIdle => 'Pomodoro · idle';
  @override
  String get pomoTrayStartFocus => 'Start focus';
  @override
  String get pomoTrayPause => 'Pause';
  @override
  String get pomoTrayResume => 'Resume';
  @override
  String get pomoTraySkip => 'Skip phase';
  @override
  String get pomoTrayStop => 'Stop and end';
  @override
  String get pomoTrayOpen => 'Open focus page';
  @override
  String get pomoNotifyFocusDoneTitle => 'Focus session complete';
  @override
  String get pomoNotifyFocusDoneBody => 'Stand up and take a break';
  @override
  String get pomoNotifyBreakDoneTitle => 'Break over';
  @override
  String get pomoNotifyBreakDoneBody => 'Ready for another focus session?';
  @override
  String get pomoMiniBreak => 'On break';
  @override
  String get pomoMiniPaused => 'Paused';
  @override
  String get pomoCsvSaved => 'CSV exported';
  @override
  String get pomoCsvEmpty => 'No records to export yet';
  @override
  String get pomoCsvColStart => 'Start';
  @override
  String get pomoCsvColEnd => 'End';
  @override
  String get pomoCsvColKind => 'Kind';
  @override
  String get pomoCsvColPlanned => 'Planned (s)';
  @override
  String get pomoCsvColActual => 'Actual (s)';
  @override
  String get pomoCsvColStatus => 'Status';
  @override
  String get pomoCsvColIndex => 'Pomodoro #';
  @override
  String get pomoCsvColBoard => 'Board';
  @override
  String get pomoCsvColStack => 'Stack';
  @override
  String get pomoCsvColCard => 'Card';
  @override
  String get pomoEnableTitle => 'Enable Pomodoro';
  @override
  String get pomoEnableSubtitle =>
      'When off, all entries (sidebar, tray, floating timer) are hidden; a running session is paused and its notification withdrawn';
  @override
  String get pomoFolderTitle => 'Choose sync folder';
  @override
  String get pomoFolderSelectHere => 'Select this folder';
  @override
  String get pomoFolderNew => 'New folder';
  @override
  String get pomoFolderNewHint => 'Folder name';
  @override
  String get pomoFolderEmpty => 'This folder is empty';
  @override
  String get pomoFolderRoot => 'Files root';
  @override
  String get pomoFolderManual => 'Enter path manually';
  @override
  String get pomoFolderResetDefault => 'Reset to default';
  @override
  String get pomoFolderLoadFailed => 'Could not list folder';
  @override
  String get pomoFolderCreateFailed => 'Could not create folder';
}
