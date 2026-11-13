// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import ServiceManagement

/// The system's login item service as the Open at login row uses it; SMAppService.mainApp in the app, a stand-in in tests.
public protocol LoginService {
    var status: SMAppService.Status { get }
    func register() throws
    func unregister() throws
}

extension SMAppService: LoginService {}

/// The Open at login row's click: while the system waits for the user's OK it opens Login Items, when the app opens at
/// login it is turned off, otherwise on. Returns the direction and the error when the system refused.
public enum LoginSwitch {
    public static func click(_ service: some LoginService, openSettings: () -> Void) -> (on: Bool, error: Error)? {
        switch service.status {
        case .requiresApproval:
            openSettings()
            return nil
        case .enabled:
            do { try service.unregister(); return nil } catch { return (false, error) }
        default:
            do { try service.register(); return nil } catch { return (true, error) }
        }
    }
}
