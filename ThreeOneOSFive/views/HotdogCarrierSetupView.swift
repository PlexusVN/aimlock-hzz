//
//  HotdogCarrierSetupView.swift
//  ThreeOneOSFive / Astra
//
//  "hotd0g Local Setup" của WQ Files 0.9.73–0.9.75: trên iOS 18 và iOS 27,
//  hotd0g cần một FileProvider carrier — một thư mục bất kỳ dưới "On My iPhone"
//  được chọn một lần. Thư mục đó chỉ được lưu bookmark, không đọc nội dung.
//
//  Không có carrier thì hotd0g vẫn chạy được trên iOS 15/16/17 (không cần),
//  nhưng trên iOS 18/27 thì mọi thư mục sẽ bị từ chối. Màn hình này chỉ nối
//  vào đúng một API native đã có: HotdogAccess.setCarrier(_:).
//

import SwiftUI
import UniformTypeIdentifiers

struct HotdogCarrierSetupView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var hasCarrier = HotdogAccess.hasCarrier
    @State private var showFolderPicker = false
    @State private var lastResult: String?
    @State private var isProbing = false
    @State private var serviceReport: String?
    @State private var identityProblem: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Carrier FileProvider", value: hasCarrier ? "Đã có" : "Chưa có")
                        .foregroundStyle(hasCarrier ? AppTheme.statusSuccess : AppTheme.statusError)
                    LabeledContent("Dịch vụ Shortcuts", value: HotdogAccess.serviceRefused ? "Đang từ chối" : "Chưa rõ")
                        .foregroundStyle(HotdogAccess.serviceRefused ? AppTheme.statusError : .secondary)
                    Text("hotd0g thử sau worse_query khi tuyến đó bị máy từ chối, và là tuyến chính trên iOS 15–18 hoặc bản đã vá worse_query.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } header: {
                    Text("hotd0g")
                } footer: {
                    Text("hotd0g không cần App Group và không cần pairing. Trên iOS 18 và iOS 27 nó cần một thư mục làm carrier; iOS 15/16/17 không cần.")
                }

                Section {
                    Button {
                        showFolderPicker = true
                    } label: {
                        Label("Chọn thư mục trên On My iPhone…", systemImage: "folder.badge.plus")
                    }

                    if let lastResult {
                        Text(lastResult)
                            .font(.footnote)
                            .foregroundStyle(lastResult.hasPrefix("Đã lưu") ? AppTheme.statusSuccess : AppTheme.statusError)
                    }
                } header: {
                    Text("Thiết lập carrier")
                } footer: {
                    Text("Mở app Tệp → On My iPhone → chọn (hoặc tạo) một thư mục bất kỳ. App chỉ lưu bookmark của thư mục đó, không đọc nội dung bên trong. Chọn lại sẽ thay carrier cũ và có hiệu lực ngay.")
                }

                Section {
                    Button {
                        probeService()
                    } label: {
                        HStack {
                            Label("Kiểm tra dịch vụ Shortcuts", systemImage: "antenna.radiowaves.left.and.right")
                            Spacer()
                            if isProbing { ProgressView() }
                        }
                    }
                    .disabled(isProbing)

                    if let serviceReport {
                        Text(serviceReport)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    if let identityProblem, !identityProblem.isEmpty {
                        Text(identityProblem)
                            .font(.footnote)
                            .foregroundStyle(AppTheme.statusError)
                    }
                } header: {
                    Text("Chẩn đoán")
                } footer: {
                    Text("hotd0g đi qua dịch vụ Siri Shortcuts (siriactionsd). Nếu dịch vụ kẹt, khởi động lại thiết bị là cách chắc chắn nhất; không cần jailbreak.")
                }

                Section {
                    Button("Xóa cache carrier và kết nối", role: .destructive) {
                        HotdogAccess.reset()
                        AccessRouteRuntime.refresh()
                        hasCarrier = HotdogAccess.hasCarrier
                        lastResult = "Đã xóa cache; lần dùng sau app sẽ dò lại carrier."
                    }
                }
            }
            .glassListSurface()
            .navigationTitle("Thiết lập hotd0g")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Xong") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .sheet(isPresented: $showFolderPicker) {
                HotdogFolderPicker { url in
                    showFolderPicker = false
                    applyCarrier(url)
                } onCancel: {
                    showFolderPicker = false
                }
            }
            .onAppear {
                hasCarrier = HotdogAccess.hasCarrier
                identityProblem = HotdogAccess.identityProblem
            }
        }
    }

    private func applyCarrier(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        let stored = HotdogAccess.setCarrier(url)
        if scoped { url.stopAccessingSecurityScopedResource() }
        hasCarrier = HotdogAccess.hasCarrier
        AccessRouteRuntime.refresh()
        lastResult = stored
            ? "Đã lưu carrier. hotd0g dùng được ngay, không cần khởi động lại app."
            : "Không lưu được carrier này. Chọn thư mục khác dưới On My iPhone rồi thử lại."
        log("hotd0g carrier setup: stored=\(stored) name=\(url.lastPathComponent)")
    }

    /// wq_hotdog_probe_service chặn vài giây và gọi XPC: phải chạy ngoài main thread.
    private func probeService() {
        guard !isProbing else { return }
        isProbing = true
        serviceReport = nil
        Task.detached(priority: .userInitiated) {
            let result = HotdogAccess.probeService()
            let report = HotdogAccess.serviceExplanation(result.state)
            let seconds = String(format: "%.1f", result.seconds)
            let stateValue = result.state.rawValue
            var text = "\(report) (\(seconds)s)"
            if let detail = result.detail, !detail.isEmpty, result.state != .answering {
                text += "\nChi tiết: \(detail)"
            }
            let summary = text
            await MainActor.run {
                isProbing = false
                serviceReport = summary
                identityProblem = HotdogAccess.identityProblem
                log("hotd0g service probe: state=\(stateValue) seconds=\(seconds)")
            }
        }
    }
}

// MARK: - Chọn thư mục làm carrier

/// UIDocumentPicker ở chế độ mở thư mục, không copy: trả về URL có security scope
/// để tạo bookmark FileProvider.
private struct HotdogFolderPicker: UIViewControllerRepresentable {
    let onSelection: (URL) -> Void
    let onCancel: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onSelection: onSelection, onCancel: onCancel)
    }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder], asCopy: false)
        picker.delegate = context.coordinator
        picker.allowsMultipleSelection = false
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        private let onSelection: (URL) -> Void
        private let onCancel: () -> Void

        init(onSelection: @escaping (URL) -> Void, onCancel: @escaping () -> Void) {
            self.onSelection = onSelection
            self.onCancel = onCancel
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            guard let url = urls.first else { onCancel(); return }
            onSelection(url)
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            onCancel()
        }
    }
}
