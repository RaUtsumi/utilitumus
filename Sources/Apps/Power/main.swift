import Foundation

if CommandLine.arguments.dropFirst() == ["--battery-scan"] { BatteryMobile.child() }
MainActor.assumeIsolated { SatelliteMain.run(PowerModule()) }
