// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import Darwin

@_silgen_name("csops")
private func csops(_ pid: pid_t, _ ops: UInt32,
                   _ useraddr: UnsafeMutableRawPointer, _ usersize: Int) -> Int32

/// JIT が使える状態かを判定する。
/// iOS では MAP_JIT 確保は通常 EPERM で、pthread_jit_write_protect_np も
/// iOS SDK に無いため、確保可否では判定しない。
/// 判定は csops の CS_DEBUGGED（デバッガ認可済み）と P_TRACED（今アタッチ中）。
/// TXM 環境（iOS 26 / A15+ / M2+）では認可済みページだけ実行可になるため、
/// 実際のコード領域認可は universal プロトコル（brk）でコア起動時に行う。
/// 未認可ページを実行するとプロセスが即死するので、ここでは実行プローブをしない。
enum JITProbe {
    private static let csOpsStatus: UInt32 = 0        // CS_OPS_STATUS
    private static let csDebugged: UInt32 = 0x1000_0000 // CS_DEBUGGED

    /// CS_DEBUGGED が立っているか（JIT 認可済み。デバッガ離脱後も残る）。
    static var isDebugged: Bool {
        var flags: UInt32 = 0
        let result = csops(getpid(), csOpsStatus, &flags, MemoryLayout<UInt32>.size)
        guard result == 0 else { return false }
        return (flags & csDebugged) != 0
    }

    /// デバッガが今アタッチされているか（P_TRACED）。
    /// TXM ハンドシェイク（brk）を発行してよいかの判定に使う。
    /// CS_DEBUGGED 確認前に brk を踏むと SIGTRAP で即死する。
    static var isDebuggerAttached: Bool {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        let result = sysctl(&mib, UInt32(mib.count), &info, &size, nil, 0)
        guard result == 0 else { return false }
        let pTraced: Int32 = 0x0000_0800 // P_TRACED
        return (info.kp_proc.p_flag & pTraced) != 0
    }

    static func probe() -> Bool { isDebugged }
}
