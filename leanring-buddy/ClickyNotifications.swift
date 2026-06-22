//
//  ClickyNotifications.swift
//  leanring-buddy
//
//  Shared app-local notification names for transient Clicky panels.
//

import Foundation

extension Notification.Name {
    static let clickyDismissPanel = Notification.Name("clickyDismissPanel")
    static let clickyShowPanel = Notification.Name("clickyShowPanel")
    static let clickyShowCommandDock = Notification.Name("clickyShowCommandDock")
    static let clickyShowTransientCommandDock = Notification.Name("clickyShowTransientCommandDock")
    static let clickyDismissCommandDock = Notification.Name("clickyDismissCommandDock")
    static let clickyToggleCommandDock = Notification.Name("clickyToggleCommandDock")
    static let clickyNotchOnboardingSizeDidChange = Notification.Name("clickyNotchOnboardingSizeDidChange")
}
