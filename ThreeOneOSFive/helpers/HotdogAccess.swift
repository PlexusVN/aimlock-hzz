//
//  HotdogAccess.swift
//  ThreeOneOSFive / Astra
//
//  Cầu nối Swift cho hotd0g (exploit/hotdog/WQHotdog.m).
//
//  hotd0g không cần App Group và không cần pairing: nó mượn siriactionsd
//  (dịch vụ Siri Shortcuts) để biến một bookmark FileProvider đã bị chỉnh sửa
//  thành sandbox extension. Vì vậy nó là tuyến duy nhất chạy được trên iOS 15–16,
//  trên iOS 18.7.2+ và trên iOS 26.7.3+/27.3 beta 2+ (nơi worse_query đã bị vá).
//
//  Quy ước mã lỗi của `wq_hotdog_token` (giữ nguyên từ bản gốc):
//    -1 đường dẫn không nằm dưới gốc hỗ trợ
//    -2 không kết nối được dịch vụ Shortcuts
//    -3 không xác định được mục tiêu (không có inode cho đường dẫn Library)
//    -4 daemon không trả token (bị từ chối, hoặc bookmark giả bị bác)
//    -5 không consume được token, hoặc token không mở được mục tiêu
//

import Foundation

enum HotdogAccess {

    // MARK: Trạng thái

    /// Có carrier FileProvider hợp lệ (đã lưu hoặc tự dò được).
    static var hasCarrier: Bool { wq_hotdog_has_carrier() }

    /// Dịch vụ Shortcuts đã trả lời ít nhất một lần trong phiên này.
    static var isAvailable: Bool { wq_hotdog_available() }

    /// Bản ký có com.apple.developer.siri hoặc get-task-allow.
    /// Chỉ để ghi Log — thực tế cả hai đều không bắt buộc.
    static var isEntitled: Bool { wq_hotdog_entitled() }

    /// Lý do thất bại gần nhất, dạng câu ngắn cho người dùng.
    static var status: String { wq_hotdog_status() }

    /// Dịch vụ Shortcuts đã từ chối cả bước kiểm tra kết nối (EPERM):
    /// nó kẹt và cần khởi động lại thiết bị.
    static var serviceRefused: Bool { wq_hotdog_service_refused() }

    /// Bản ký không khớp ứng dụng đã cài (đổi bundle ID / app chưa đăng ký).
    static var identityProblem: String? { wq_hotdog_identity_problem() }

    // MARK: Carrier

    /// Lưu carrier do UIDocumentPicker trả về (thư mục "On My iPhone" là đủ,
    /// không cần iCloud Drive). Chọn mục mới sẽ thay carrier cũ và dùng được ngay.
    @discardableResult
    static func setCarrier(_ url: URL) -> Bool { wq_hotdog_set_carrier_url(url) }

    // MARK: Truy cập

    /// Đường dẫn có nằm dưới gốc hotd0g chạm được không
    /// (/private/var/mobile, .../Containers, .../Media, .../Library).
    static func supports(_ path: String) -> Bool { wq_hotdog_supports(path) }

    /// Lấy handle sandbox-extension cho `path` (>= 0) hoặc mã lỗi âm.
    /// Handle thu được giải phóng bằng `sandbox_extension_release`, giống worse_query.
    static func token(for path: String) -> Int64 { wq_hotdog_token(path) }

    /// Liệt kê thư mục sau khi đã được cấp quyền. nil khi hotd0g không chạm được.
    static func listDirectory(_ path: String) -> [String]? { wq_hotdog_list_dir(path) }

    // MARK: Vòng đời

    /// Quên cache kết nối/carrier — gọi khi đổi Access Route hoặc chọn carrier mới.
    static func reset() { wq_hotdog_reset() }

    /// Hỏi dịch vụ Shortcuts (siriactionsd) có đang trả lời không.
    /// Chặn vài giây: tuyệt đối không gọi trên main thread.
    static func probeService() -> (state: WQHotdogServiceState, seconds: TimeInterval, detail: String?) {
        var seconds: TimeInterval = 0
        // Tham số thứ hai của wq_hotdog_probe_service là `NSString *_Nullable *_Nullable`:
        // Swift nhập nó thành AutoreleasingUnsafeMutablePointer<NSString?>?, nên biến phải
        // là NSString? (biến String? cho ra AutoreleasingUnsafeMutablePointer<String?> — sai kiểu).
        var detail: NSString?
        let state = wq_hotdog_probe_service(&seconds, &detail)
        return (state, seconds, detail.map { $0 as String })
    }

    /// Câu giải thích cho người dùng theo trạng thái dịch vụ.
    static func serviceExplanation(_ state: WQHotdogServiceState) -> String {
        switch state {
        case .answering:
            return "Dịch vụ Shortcuts đang trả lời bình thường."
        case .notRunning:
            return "Dịch vụ Shortcuts không chạy. Mở ứng dụng Phím tắt một lần rồi thử lại."
        case .notAnswering:
            return "Dịch vụ Shortcuts không phản hồi kịp. Khởi động lại thiết bị rồi thử lại."
        case .refusing:
            return "Dịch vụ Shortcuts đang từ chối (EPERM). Cần khởi động lại thiết bị."
        default:
            return "Không xác định được trạng thái dịch vụ Shortcuts."
        }
    }
}

// MARK: - Nối log vào màn hình Log của app

enum HotdogLogging {
    /// Gọi một lần lúc khởi động để log của hotd0g vào chung màn hình Log.
    static func install() {
        AimlockHotdogSetLogSink { message in
            log("hotd0g: \(message)")
        }
    }
}
