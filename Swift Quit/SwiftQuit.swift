//
//  SwiftQuit.swift
//  Swift Quit
//
//  Created by Johnny Baird on 5/25/22.
//

import Foundation
import AppKit
import AXSwift
import Swindler
import PromiseKit

class SwiftQuit {
    private static let excludedServices: Set<String> = [
        "/System/Library/CoreServices/Spotlight.app",
        "/System/Library/CoreServices/Finder.app",
        "/System/Library/CoreServices/NotificationCenter.app"
    ]

    class func activateAutomaticAppClosing(state: Swindler.State) {
        state.on { (event: WindowDestroyedEvent) in
            if !event.window.application.knownWindows.isEmpty {
                print("Application still has windows; aborting")
                return
            }

            let processIdentifier = event.window.application.processIdentifier
            closeApplication(pid: processIdentifier, eventApp: event.window.application)
        }
    }

    class func closeApplication(pid: Int32, eventApp: Swindler.Application) {
        let myAppPid = ProcessInfo.processInfo.processIdentifier
        guard myAppPid != pid else { return }

        guard let app = NSRunningApplication(processIdentifier: pid) else {
            print("Application with PID \(pid) no longer running")
            return
        }

        guard let bundleURL = app.bundleURL else {
            print("Application with PID \(pid) has no bundle URL")
            return
        }

        guard app.isFinishedLaunching else { return }

        let applicationPath = bundleURL.standardizedFileURL.path
        guard !excludedServices.contains(applicationPath) else { return }
        guard AppSettings.shared.effectiveQuitAction(for: applicationPath) != nil else { return }

        let closeDelay = AppSettings.shared.closeDelay
        DispatchQueue.main.asyncAfter(deadline: .now() + .seconds(closeDelay)) {
            guard eventApp.knownWindows.isEmpty, !app.isTerminated else { return }
            guard let action = AppSettings.shared.effectiveQuitAction(for: applicationPath) else { return }
            terminateApplication(app: app, action: action, eventApp: eventApp)
        }
    }

    class func shouldCloseApplication(applicationName: String) -> Bool {
        AppSettings.shared.effectiveQuitAction(for: applicationName) != nil
    }

    class func terminateApplication(
        app: NSRunningApplication,
        action: AppSettings.AppQuitAction = .quit,
        eventApp: Swindler.Application? = nil
    ) {
        let name = app.localizedName ?? "<no_name>"
        switch action {
        case .keepRunning:
            print("Kept running in background: \(name)")
        case .quit:
            print("Terminated \(name)")
            app.terminate()
        case .forceQuit:
            print("Terminating (with force fallback): \(name)")
            app.terminate()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                guard !app.isTerminated else { return }
                if let eventApp, !eventApp.knownWindows.isEmpty { return }
                print("Force terminated \(name)")
                app.forceTerminate()
            }
        }
    }
}
