import XCTest
@testable import LegionInterlink

final class GaiaStatusTests: XCTestCase {
    func testStartedGaiaIsGreenRegardlessOfTickMode() {
        for mode in ["active", "dormant", "dreaming", "future-mode"] {
            let status = GaiaStatus.from(DaemonAPI.Response(
                data: ["started": true, "tick_mode": mode], statusCode: 200
            ))

            XCTAssertEqual(status.state, .running, mode)
            XCTAssertEqual(status.state.color, TerminalTheme.green, mode)
            XCTAssertEqual(status.tickMode, mode)
        }
    }

    func testStartedGaiaWithoutTickModeIsStillRunning() {
        let status = GaiaStatus.from(DaemonAPI.Response(data: ["started": true], statusCode: 200))

        XCTAssertEqual(status.state, .running)
        XCTAssertNil(status.tickMode)
    }

    func testStoppedGaiaOverridesTickModeForSuccessAndServiceUnavailable() {
        for code in [200, 503] {
            let status = GaiaStatus.from(DaemonAPI.Response(
                data: ["started": false, "tick_mode": "active"], statusCode: code
            ))

            XCTAssertEqual(status.state, .stopped)
            XCTAssertEqual(status.state.color, TerminalTheme.gray)
            XCTAssertNil(status.tickMode)
        }
    }

    func testMalformedSuccessfulResponsesAreUnknownNotStopped() {
        let payloads: [Any?] = [nil, [], [:], ["started": "false"], ["started": NSNull()]]
        for payload in payloads {
            let status = GaiaStatus.from(DaemonAPI.Response(data: payload, statusCode: 200))

            XCTAssertEqual(status.state, .unknown)
            XCTAssertNotEqual(status.state.color, TerminalTheme.green)
        }
    }

    func testErrorsCannotReportRunningOrAssumeStopped() {
        let responses = [
            DaemonAPI.Response(data: nil, statusCode: nil),
            DaemonAPI.Response(data: ["started": true], statusCode: 503),
            DaemonAPI.Response(data: ["error": "unavailable"], statusCode: 503),
            DaemonAPI.Response(data: ["started": false], statusCode: 500),
            DaemonAPI.Response(data: ["started": true], statusCode: 401)
        ]
        for response in responses {
            let status = GaiaStatus.from(response)

            XCTAssertEqual(status.state, .unavailable)
            XCTAssertEqual(status.state.color, TerminalTheme.red)
            XCTAssertNil(status.tickMode)
        }
    }

    func testMetricsMatchDaemonStatusContract() {
        let status = GaiaStatus.from(DaemonAPI.Response(data: [
            "started": true,
            "sessions": 3,
            "active_channels": ["cli", "slack"],
            "sensory_buffer": ["depth": 7, "max_capacity": 250]
        ], statusCode: 200))

        XCTAssertEqual(status.activeSessions, 3)
        XCTAssertEqual(status.channels, ["cli", "slack"])
        XCTAssertEqual(status.bufferSize, "7/250")
    }

    func testPartialBufferDoesNotInventDepthOrCapacity() {
        let depthOnly = GaiaStatus.from(DaemonAPI.Response(data: [
            "started": true, "sensory_buffer": ["depth": 7]
        ], statusCode: 200))
        let capacityOnly = GaiaStatus.from(DaemonAPI.Response(data: [
            "started": true, "sensory_buffer": ["max_capacity": 250]
        ], statusCode: 200))
        let missing = GaiaStatus.from(DaemonAPI.Response(data: ["started": true], statusCode: 200))

        XCTAssertEqual(depthOnly.bufferSize, "7 items")
        XCTAssertEqual(capacityOnly.bufferSize, "")
        XCTAssertEqual(missing.bufferSize, "")
    }
}
