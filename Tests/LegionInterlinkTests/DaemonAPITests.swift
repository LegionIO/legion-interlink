import XCTest
@testable import LegionInterlink

final class DaemonAPITests: XCTestCase {
    func testServiceUnavailablePreservesStoppedPayloadWithoutMarkingSuccess() async {
        let response = await response(statusCode: 503, body: #"{"data":{"started":false}}"#)

        XCTAssertFalse(response.ok)
        XCTAssertEqual(response.statusCode, 503)
        XCTAssertEqual((response.data as? [String: Any])?["started"] as? Bool, false)
        XCTAssertEqual(GaiaStatus.from(response).state, .stopped)
    }

    func testWrappedRunningResponseReachesGaiaParser() async {
        let response = await response(statusCode: 200, body: #"{"data":{"started":true,"tick_mode":"dormant","sensory_buffer":{"depth":0,"max_capacity":1000}}}"#)
        let status = GaiaStatus.from(response)

        XCTAssertTrue(response.ok)
        XCTAssertEqual(status.state, .running)
        XCTAssertEqual(status.tickMode, "dormant")
        XCTAssertEqual(status.bufferSize, "0/1000")
    }

    func testUnwrappedObjectsAndArraysRemainAvailableToOtherCallers() async {
        let object = await response(statusCode: 200, body: #"{"enabled":true}"#)
        let array = await response(statusCode: 200, body: #"[{"name":"worker"}]"#)

        XCTAssertTrue(object.ok)
        XCTAssertEqual((object.data as? [String: Any])?["enabled"] as? Bool, true)
        XCTAssertTrue(array.ok)
        XCTAssertEqual((array.data as? [[String: Any]])?.first?["name"] as? String, "worker")
    }

    func testServerErrorCannotBeMisinterpretedAsStopped() async {
        let response = await response(statusCode: 500, body: #"{"data":{"started":false}}"#)

        XCTAssertFalse(response.ok)
        XCTAssertEqual(response.statusCode, 500)
        XCTAssertEqual(GaiaStatus.from(response).state, .unavailable)
    }

    func testInvalidJSONPreservesHTTPFailureAndDoesNotClaimStopped() async {
        let response = await response(statusCode: 503, body: "Service Unavailable")

        XCTAssertFalse(response.ok)
        XCTAssertEqual(response.statusCode, 503)
        XCTAssertNil(response.data)
        XCTAssertEqual(GaiaStatus.from(response).state, .unavailable)
    }

    func testConnectionFailureReplacesRunningStatusWithUnavailable() async {
        let running = await response(statusCode: 200, body: #"{"data":{"started":true}}"#)
        let disconnected = await response(statusCode: 0, body: "")

        XCTAssertEqual(GaiaStatus.from(running).state, .running)
        XCTAssertFalse(disconnected.ok)
        XCTAssertNil(disconnected.statusCode)
        XCTAssertNil(disconnected.data)
        XCTAssertEqual(GaiaStatus.from(disconnected).state, .unavailable)
    }

    private func response(statusCode: Int, body: String) async -> DaemonAPI.Response {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DaemonResponseProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        var request = URLRequest(url: URL(string: "https://interlink.invalid/api/gaia/status")!)
        request.setValue(String(statusCode), forHTTPHeaderField: "Test-Status")
        request.setValue(body, forHTTPHeaderField: "Test-Body")
        return await DaemonAPI.perform(request, session: session)
    }
}

private final class DaemonResponseProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.host == "interlink.invalid"
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let code = Int(request.value(forHTTPHeaderField: "Test-Status")!)!
        guard code != 0 else {
            client?.urlProtocol(self, didFailWithError: URLError(.cannotConnectToHost))
            return
        }
        let response = HTTPURLResponse(url: request.url!, statusCode: code, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(request.value(forHTTPHeaderField: "Test-Body")!.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
