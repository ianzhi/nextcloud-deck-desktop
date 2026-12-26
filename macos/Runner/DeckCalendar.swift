// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import Cocoa
import EventKit
import FlutterMacOS

/// 系统日历：卡片的到期日和系统日历日程双向同步（EventKit）。
///
/// 应用侧存「卡片 id → 日程 id + 上次同步基线」的对照表，所以这里不需要业务状态：
/// 只负责把日程现状如实读回去，谁改了什么由 Dart 侧判断。
///
/// 通道方法：
/// - `ensureAccess` → Bool：申请并返回是否拿到日历权限
/// - `ensureCalendar` → {id, title}：找一个本应用用的日历，没有就建
/// - `listCalendars` → [{id, title, source, writable}]
/// - `upsertEvent`({eventId?, calendarId, title, notes, url?, startMs, allDay}) → String
/// - `readEvents`({eventIds}) → [{eventId, title, startMs, allDay, modifiedMs, calendarId}]
/// - `deleteEvent`({eventId}) → true
final class DeckCalendarChannel {
  private let store = EKEventStore()
  private let channel: FlutterMethodChannel

  /// 应用自己建的那个日历叫什么。用户可以在「写入哪个日历」里换成别的。
  private static let ownCalendarTitle = "Deck Desktop"

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "deck/calendar", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(FlutterMethodNotImplemented)
        return
      }
      self.handle(call, result)
    }
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    switch call.method {
    case "ensureAccess":
      requestAccess { result($0) }
    case "ensureCalendar":
      requestAccess { granted in
        guard granted else {
          result(nil)
          return
        }
        do {
          let calendar = try self.ownCalendar()
          result(["id": calendar.calendarIdentifier, "title": calendar.title])
        } catch {
          result(
            FlutterError(
              code: "calendar", message: "无法创建日历：\(error.localizedDescription)", details: nil))
        }
      }
    case "listCalendars":
      requestAccess { granted in
        guard granted else {
          result([])
          return
        }
        let calendars = self.store.calendars(for: .event).map { cal in
          [
            "id": cal.calendarIdentifier,
            "title": cal.title,
            "source": cal.source.title,
            "writable": !cal.isImmutable && cal.allowsContentModifications,
          ]
        }
        result(calendars)
      }
    case "upsertEvent":
      guard let args = call.arguments as? [String: Any] else {
        result(FlutterError(code: "args", message: "缺少参数", details: nil))
        return
      }
      requestAccess { granted in
        guard granted else {
          result(FlutterError(code: "denied", message: "没有日历权限", details: nil))
          return
        }
        do {
          result(try self.upsert(args))
        } catch {
          result(
            FlutterError(
              code: "upsert", message: "写入日历失败：\(error.localizedDescription)", details: nil))
        }
      }
    case "readEvents":
      guard let args = call.arguments as? [String: Any],
        let ids = args["eventIds"] as? [String]
      else {
        result([])
        return
      }
      requestAccess { granted in
        guard granted else {
          // 拿不到权限时结果为空会让应用误判成「日程被删光」，这里直接报错。
          result(FlutterError(code: "denied", message: "没有日历权限", details: nil))
          return
        }
        result(ids.compactMap { self.state(of: $0) })
      }
    case "deleteEvent":
      guard let args = call.arguments as? [String: Any],
        let eventId = args["eventId"] as? String
      else {
        result(false)
        return
      }
      requestAccess { granted in
        guard granted, let event = self.store.event(withIdentifier: eventId) else {
          // 事件已经被用户在日历里删掉了，当成功处理。
          result(true)
          return
        }
        do {
          try self.store.remove(event, span: .thisEvent, commit: true)
          result(true)
        } catch {
          result(
            FlutterError(
              code: "delete", message: "删除日程失败：\(error.localizedDescription)", details: nil))
        }
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: - 权限

  private func requestAccess(_ done: @escaping (Bool) -> Void) {
    if #available(macOS 14.0, *) {
      if EKEventStore.authorizationStatus(for: .event) == .fullAccess {
        done(true)
        return
      }
      store.requestFullAccessToEvents { granted, _ in
        DispatchQueue.main.async { done(granted) }
      }
    } else {
      if EKEventStore.authorizationStatus(for: .event) == .authorized {
        done(true)
        return
      }
      store.requestAccess(to: .event) { granted, _ in
        DispatchQueue.main.async { done(granted) }
      }
    }
  }

  // MARK: - 日历

  /// 优先找同名日历；没有就建一个本地日历（不绑任何账号，删掉应用也不影响别的日历）。
  private func ownCalendar() throws -> EKCalendar {
    if let existing = store.calendars(for: .event).first(where: {
      $0.title == Self.ownCalendarTitle && $0.allowsContentModifications
    }) {
      return existing
    }
    let calendar = EKCalendar(for: .event, eventStore: store)
    calendar.title = Self.ownCalendarTitle
    calendar.source =
      store.sources.first(where: { $0.sourceType == .local }) ?? store.defaultCalendarForNewEvents?.source
    guard calendar.source != nil else {
      throw NSError(
        domain: "deck.calendar", code: 1,
        userInfo: [NSLocalizedDescriptionKey: "系统里没有可写入的本地日历源"])
    }
    calendar.cgColor = NSColor.systemBlue.cgColor
    try store.saveCalendar(calendar, commit: true)
    return calendar
  }

  // MARK: - 读回

  /// 一条日程的现状。日程已经不在了就返回 nil（调用方按「被删除」处理）。
  private func state(of eventId: String) -> [String: Any]? {
    guard let event = store.event(withIdentifier: eventId) else { return nil }
    return [
      "eventId": event.eventIdentifier ?? eventId,
      "title": event.title ?? "",
      "startMs": Int(event.startDate.timeIntervalSince1970 * 1000),
      "allDay": event.isAllDay,
      "modifiedMs": Int((event.lastModifiedDate ?? event.startDate).timeIntervalSince1970 * 1000),
      "calendarId": event.calendar?.calendarIdentifier ?? "",
    ]
  }

  // MARK: - 事件

  private func upsert(_ args: [String: Any]) throws -> String {
    let eventId = args["eventId"] as? String
    let event: EKEvent
    if let eventId, let existing = store.event(withIdentifier: eventId) {
      event = existing
    } else {
      event = EKEvent(eventStore: store)
      let calendarId = args["calendarId"] as? String
      if let calendarId,
        let target = store.calendar(withIdentifier: calendarId),
        target.allowsContentModifications
      {
        event.calendar = target
      } else {
        event.calendar = try ownCalendar()
      }
    }

    let startMs = (args["startMs"] as? NSNumber)?.doubleValue ?? 0
    let start = Date(timeIntervalSince1970: startMs / 1000)
    let allDay = args["allDay"] as? Bool ?? false
    if allDay {
      // 全天事件：EventKit 要求 end 至少是下一天。
      event.isAllDay = true
      event.startDate = Calendar.current.startOfDay(for: start)
      event.endDate = Calendar.current.date(byAdding: .day, value: 1, to: event.startDate)!
    } else {
      event.isAllDay = false
      event.startDate = start
      event.endDate = start.addingTimeInterval(30 * 60)
    }

    event.title = args["title"] as? String ?? ""
    event.notes = args["notes"] as? String
    if let urlString = args["url"] as? String, let url = URL(string: urlString) {
      event.url = url
    }
    try store.save(event, span: .thisEvent, commit: true)
    return event.eventIdentifier ?? ""
  }
}
