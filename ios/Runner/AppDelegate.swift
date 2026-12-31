import BackgroundTasks
import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private static let refreshTaskId = "com.gzspace.refresh"
  private var backgroundChannel: FlutterMethodChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // BGAppRefreshTask：系统在合适时机把 App 唤醒（机会式，不保证频率）。
    BGTaskScheduler.shared.register(
      forTaskWithIdentifier: Self.refreshTaskId,
      using: nil
    ) { [weak self] task in
      self?.handleRefresh(task)
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "BackgroundScheduler") else {
      return
    }
    let channel = FlutterMethodChannel(
      name: "gzspace/background",
      binaryMessenger: registrar.messenger()
    )
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
    backgroundChannel = channel
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "apply":
      let wake = (args["wakeAtMillis"] as? NSNumber)?.doubleValue
      let reminders = args["reminders"] as? [[String: Any]] ?? []
      if let dbPath = args["dbPath"] as? String, !dbPath.isEmpty {
        UserDefaults.standard.set(dbPath, forKey: "ru41.dbPath")
      }
      scheduleWake(wake)
      scheduleReminders(reminders)
      result(nil)
    case "configure":
      if let dbPath = args["dbPath"] as? String, !dbPath.isEmpty {
        UserDefaults.standard.set(dbPath, forKey: "ru41.dbPath")
      }
      result(nil)
    case "cancelReminders":
      cancelReminders()
      result(nil)
    case "clearWake":
      BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: Self.refreshTaskId)
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func scheduleWake(_ atMillis: Double?) {
    BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: Self.refreshTaskId)
    guard let atMillis else { return }
    let request = BGAppRefreshTaskRequest(identifier: Self.refreshTaskId)
    request.earliestBeginDate = Date(timeIntervalSince1970: atMillis / 1000.0)
    // 模拟器/系统可能拒绝（次数配额），失败只是没有后台唤醒。
    try? BGTaskScheduler.shared.submit(request)
  }

  private func scheduleReminders(_ reminders: [[String: Any]]) {
    cancelReminders()
    let center = UNUserNotificationCenter.current()
    for item in reminders {
      guard
        let id = (item["id"] as? NSNumber)?.intValue,
        let atMillis = (item["atMillis"] as? NSNumber)?.doubleValue,
        atMillis > Date().timeIntervalSince1970 * 1000
      else { continue }
      let content = UNMutableNotificationContent()
      content.title = (item["title"] as? String) ?? "待办提醒"
      content.body = (item["body"] as? String) ?? ""
      content.sound = .default
      let date = Date(timeIntervalSince1970: atMillis / 1000.0)
      let components = Calendar.current.dateComponents(
        [.year, .month, .day, .hour, .minute, .second],
        from: date
      )
      let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
      let request = UNNotificationRequest(
        identifier: "gzspace.reminder.\(id)",
        content: content,
        trigger: trigger
      )
      center.add(request)
    }
  }

  private func cancelReminders() {
    let center = UNUserNotificationCenter.current()
    center.getPendingNotificationRequests { requests in
      let ids = requests
        .map(\.identifier)
        .filter { $0.hasPrefix("gzspace.reminder.") }
      center.removePendingNotificationRequests(withIdentifiers: ids)
    }
  }

  /// 后台刷新：直接调 ru41 FFI 跑一轮引擎（不启动 FlutterEngine）。
  ///
  /// 失败/没有可用报告时退回「该刷新了」通知，点开回前台补跑。
  private func handleRefresh(_ task: BGTask) {
    let report = runHeadlessOnce()
    if let next = (report?["next_due_in_secs"] as? NSNumber)?.doubleValue, next >= 0 {
      scheduleWake(Date().timeIntervalSince1970 * 1000 + next * 1000)
    } else {
      scheduleWake(nil)
    }
    let ok = (report?["all_ok"] as? Bool) ?? false
    if report == nil || !ok {
      let content = UNMutableNotificationContent()
      content.title = "gzspace"
      content.body = report == nil
        ? "后台刷新没跑起来，点开重试"
        : "后台任务有失败，点开查看"
      content.sound = .default
      UNUserNotificationCenter.current().add(
        UNNotificationRequest(
          identifier: "gzspace.wake",
          content: content,
          trigger: nil
        )
      )
    }
    task.setTaskCompleted(success: ok)
  }

  /// 同步跑一轮 ru41 引擎；返回报告 JSON（失败返回 nil）。
  private func runHeadlessOnce() -> [String: Any]? {
    guard
      let db = UserDefaults.standard.string(forKey: "ru41.dbPath"),
      !db.isEmpty
    else { return nil }

    var handle: OpaquePointer?
    let openJSON = #"{"db_path":"\#(db)"}"#
    let openRC = openJSON.withCString { ru41_open($0, &handle) }
    guard openRC == 0, let handle else { return nil }
    defer { ru41_close(handle) }

    var out: UnsafeMutablePointer<CChar>?
    let request = #"{"timeout_secs":90}"#
    let runRC = request.withCString { ru41_engine_run_once(handle, $0, &out) }
    guard let out else { return nil }
    defer { ru41_free_string(out) }
    guard runRC == 0 else { return nil }

    let text = String(cString: out)
    guard let data = text.data(using: .utf8) else { return nil }
    return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
  }
}
