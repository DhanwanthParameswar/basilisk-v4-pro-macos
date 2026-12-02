import Foundation
import IOKit.hid
import os

/// Wired (1532:00E2) and HyperSpeed dongle (1532:00E3) transport.
/// Both expose the same 90-byte vendor feature report on the 0xFF00 control interface.
/// The dongle relays over 2.4 GHz, so replies arrive asynchronously (status busy/timeout
/// for a few polls) — we poll GetReport and resend on timeout instead of assuming an
/// immediate answer. All I/O runs on one serial queue so commands never interleave.
final class HIDTransport: RazerTransport, @unchecked Sendable {
    let kind: TransportKind
    let device: IOHIDDevice
    private let queue = DispatchQueue(label: "basilisk.hid", qos: .userInitiated)
    private var transaction: UInt8 = 0x10
    private var isOpen = false
    /// Set from any thread by `close()` so an in-flight transaction stops at its next poll instead
    /// of holding the queue (and anyone waiting on it) for its whole retry budget.
    private let closing = OSAllocatedUnfairLock(initialState: false)

    init(device: IOHIDDevice, kind: TransportKind) {
        self.device = device
        self.kind = kind
        isOpen = IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeNone)) == kIOReturnSuccess
    }

    func send(_ cmd: RazerCommand) async throws -> RazerResponse {
        try await run(cmd, quick: false)
    }

    /// A short-budget send for discovery and wake checks: an asleep mouse behind the dongle never
    /// answers, and the full retry budget would hold the link for seconds each time we look.
    func probe(_ cmd: RazerCommand) async throws -> RazerResponse {
        try await run(cmd, quick: true)
    }

    private func run(_ cmd: RazerCommand, quick: Bool) async throws -> RazerResponse {
        try await withCheckedThrowingContinuation { cont in
            queue.async {
                cont.resume(with: Result { try self.transact(cmd, quick: quick) })
            }
        }
    }

    /// Never blocks the caller: the device is closed on the I/O queue once the current transaction ends.
    func close() {
        closing.withLock { $0 = true }
        queue.async {
            if self.isOpen { IOHIDDeviceClose(self.device, IOOptionBits(kIOHIDOptionsTypeNone)) }
            self.isOpen = false
        }
    }

    // MARK: - Private (runs on `queue`)

    private func nextTransaction() -> UInt8 {
        // Rotate the transaction id so a stale reply to a previous command can never match.
        // Stay within 0x10…0x1F: the dongle treats the top 3 bits as a device slot and answers
        // anything ≥ 0x20 with status "timeout" without relaying it to the mouse.
        transaction = transaction >= 0x1F ? 0x10 : transaction + 1
        return transaction
    }

    private func transact(_ cmd: RazerCommand, quick: Bool) throws -> RazerResponse {
        guard isOpen, !closing.withLock({ $0 }) else { throw TransportError.notConnected }
        let wireless = kind == .dongle
        let sends = quick ? 2 : (wireless ? 4 : 2)
        let polls = quick ? (wireless ? 14 : 8) : (wireless ? 40 : 15)
        let firstWait: useconds_t = wireless ? 12_000 : 3_000
        let pollWait: useconds_t = wireless ? 15_000 : 4_000

        for _ in 0..<sends {
            let tx = nextTransaction()
            var out = RazerPacket.encode(cmd, transaction: tx)
            let set = IOHIDDeviceSetReport(device, kIOHIDReportTypeFeature, 0, &out, out.count)
            if set != kIOReturnSuccess {
                if set == kIOReturnNotAttached || set == kIOReturnNoDevice { throw TransportError.notConnected }
                usleep(20_000)
                continue
            }
            usleep(firstWait)

            poll: for _ in 0..<polls {
                if closing.withLock({ $0 }) { throw TransportError.notConnected }
                var inb = [UInt8](repeating: 0, count: RazerPacket.length)
                var len = CFIndex(RazerPacket.length)
                let get = IOHIDDeviceGetReport(device, kIOHIDReportTypeFeature, 0, &inb, &len)
                if get == kIOReturnSuccess,
                   let (rtx, resp) = RazerPacket.decode(inb),
                   rtx == tx, resp.cls == cmd.cls, resp.id == cmd.id {
                    switch resp.status {
                    case .ok: return resp
                    case .unsupported: throw TransportError.unsupported
                    case .failure: throw TransportError.failed
                    case .timeout: break poll          // dongle lost the RF round-trip → resend
                    case .busy, .new: break            // keep polling
                    }
                } else if get == kIOReturnNotAttached || get == kIOReturnNoDevice {
                    throw TransportError.notConnected
                }
                usleep(pollWait)
            }
        }
        throw TransportError.timeout
    }
}
