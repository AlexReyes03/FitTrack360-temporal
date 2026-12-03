import ContactsUI
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var contactPicker: ContactPickerChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "ContactPickerChannel") {
      contactPicker = ContactPickerChannel(messenger: registrar.messenger())
    }
  }
}

/// O7: selector de contactos del sistema (`CNContactPickerViewController`).
/// Corre fuera del proceso de la app y solo devuelve el teléfono elegido,
/// así que no pide acceso a Contactos ni necesita `NSContactsUsageDescription`.
final class ContactPickerChannel: NSObject, CNContactPickerDelegate {
  private let channel: FlutterMethodChannel
  private var pending: FlutterResult?

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "fittrack360/contact_picker", binaryMessenger: messenger)
    super.init()
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "pickPhone" else {
        result(FlutterMethodNotImplemented)
        return
      }
      self?.present(result: result)
    }
  }

  private func present(result: @escaping FlutterResult) {
    guard pending == nil else {
      result(FlutterError(code: "busy", message: "Ya hay un selector abierto", details: nil))
      return
    }
    guard let root = Self.topViewController() else {
      result(FlutterError(code: "unavailable", message: "Sin pantalla para el selector", details: nil))
      return
    }
    pending = result
    let picker = CNContactPickerViewController()
    picker.delegate = self
    picker.displayedPropertyKeys = [CNContactPhoneNumbersKey]
    picker.predicateForEnablingContact = NSPredicate(format: "phoneNumbers.@count > 0")
    picker.predicateForSelectionOfContact = NSPredicate(format: "phoneNumbers.@count == 1")
    root.present(picker, animated: true)
  }

  func contactPicker(_ picker: CNContactPickerViewController, didSelect contact: CNContact) {
    finish(contact: contact, phone: contact.phoneNumbers.first?.value)
  }

  func contactPicker(_ picker: CNContactPickerViewController, didSelect contactProperty: CNContactProperty) {
    finish(contact: contactProperty.contact, phone: contactProperty.value as? CNPhoneNumber)
  }

  func contactPickerDidCancel(_ picker: CNContactPickerViewController) {
    pending?(nil)
    pending = nil
  }

  private func finish(contact: CNContact, phone: CNPhoneNumber?) {
    guard let phone = phone else {
      pending?(nil)
      pending = nil
      return
    }
    let name = CNContactFormatter.string(from: contact, style: .fullName) ?? ""
    pending?(["phone": phone.stringValue, "name": name])
    pending = nil
  }

  private static func topViewController() -> UIViewController? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    let window = scenes.flatMap { $0.windows }.first { $0.isKeyWindow }
    var top = window?.rootViewController
    while let presented = top?.presentedViewController {
      top = presented
    }
    return top
  }
}
