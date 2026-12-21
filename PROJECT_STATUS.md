## Build 2.5 (63): Bản chỉ dùng hotd0g

Chốt lại ma trận tuyến còn đúng một nhà cung cấp: hotd0g. `ExploitSupportPolicy.accessProvider` và `effectiveAccessProvider` chỉ trả `.hotdog` (trong phạm vi đã xác minh của hotd0g) hoặc `.unsupported`; tuyến 3105 (kernel) và worse_query không còn đường nào được chọn, chuỗi fallback theo App Group bị bỏ. `supports3105` / `supportsWorseQuery` / `supportsKernelExploit` ghim cứng `false` nhưng vẫn giữ khai báo để caller và self-check liệt kê đủ ma trận. Luồng khởi động không còn dò App Group hay chờ engine thứ hai; ngoài phạm vi hotd0g thì báo "Không hỗ trợ" ngay theo phiên bản iOS. Màn hình giới thiệu hiển thị `hotd0g` cho mọi nhóm iOS hỗ trợ.

Kiểm chứng: `EnginePolicySelfCheck` (428 khẳng định) và `EngineDispatchSelfCheck` viết lại theo hợp đồng một tuyến; `IOSCompatibilitySelfCheck` (20 mục) chạy thật trên Linux + Swift 6.0.3. Toàn bộ suite Linux: 96 test OK (9 skip vì CryptoKit/ObjC ARC/SecTrust chỉ có trên macOS), `check_production.py` OK, 6 script CI OK. **UNTESTED**: chưa có Xcode/iOS SDK nên chưa build IPA, chưa chạy trên máy thật; tuyến hotd0g thật (carrier + siriactionsd) vẫn chưa được xác nhận trên thiết bị.

## Build 2.4 (54): Luồng quyền patch/restore theo iTech

Ghép scoped Viet99/BQCore từ iTech cho nhánh ứng viên 27.2.1–27.3.x. Giữ 3105/WQ hiện có, xác minh container trước commit và handle dùng chung apply/restore. Giao diện, bảo mật, server và payload targets không đổi. Chi tiết tại docs/ITECH_PATCH_SYNC_20261124.md.

## Build 2.4 (53): Đối chiếu Astra và ràng buộc lịch sử restore

Đối chiếu lõi patch, executor, định danh, TLS, crypto và session với source Astra người dùng chỉ định. Giữ các cải tiến Aimlock và contract generic hiện tại. Truy baseline chỉ nhận record cùng container fingerprint, bỏ giao dịch rolledBack và ngắt lineage khi có payload xen giữa không khớp. Thêm regression container cũ/mới cùng bytes. Xem docs/ASTRA_SYNC_20261124.md.

## Build 2.4 (52): Xóa đúng file do chuỗi patch tạo mới

- Restore trực tiếp giờ lần theo chuỗi nguồn gốc của từng file khi nhiều chức năng ghi cùng đường dẫn.
- Nếu các lớp patch trước đã tắt, restore không hồi sinh lại dữ liệu của chúng; khi file không tồn tại trước chuỗi patch, tắt chức năng cuối cùng sẽ xóa file và xác minh `ENOENT` trước khi ghi trạng thái OFF.
- Patch bật trước vẫn có thể tắt độc lập mà không làm mất dữ liệu của patch bật sau còn hoạt động.
- AirLift hiện không có ABI xóa/đọc file từ xa, vì vậy app không còn hiển thị OFF giả khi dữ liệu vẫn còn; thao tác tắt sẽ giữ trạng thái ON và báo không hỗ trợ restore.
- Bổ sung hồi quy cho cả baseline có file sẵn và baseline không có file.

## Build 2.4 (51): Giảm giật khi bật chức năng và chuyển tab

Thẻ chức năng đọc snapshot trong bộ nhớ, không mở journal/metadata/ảnh từ body. Worker nền đọc mỗi project một lần, gom các yêu cầu refresh, ưu tiên công tắc hiện tại trước lịch sử cũ và bỏ kết quả cũ bằng generation. Dừng quét hiển thị khi bắt đầu giao dịch; nhật ký và quyền ghi thực tế vẫn được kiểm tra ở đường thao tác, cache không cấp quyền. Intent OFF/commit ON cập nhật hiển thị ngay. Chỉ cập nhật metadata của activation hiện tại và bỏ quét occupancy khi overlap đã được cho phép. Ảnh vẫn từ URL server, giải mã thumbnail tối đa 256px và staging trên worker, commit cache sau kiểm tra URL/hủy để không nhận ảnh cũ. Tab mở lần đầu khi chọn, giữ navigation/scroll khi quay lại, bỏ cross-fade toàn màn hình và material dưới tab bar; giữ video gốc. Catalog và guides decode nền. Thêm kiểm tra 10.000 lượt đọc hiển thị không đọc journal, coalescing, early publication, stale-result rejection, đối chiếu journal thật và decoder UIKit/ImageIO trên simulator. Chưa đo FPS trên các iPhone người dùng phản ánh.

## Build 2.4 (50): Giữ giao diện phản hồi khi bật patch trực tiếp

Tách JSON/base64, giải mã artifact, checksum, staging và decode .3105 khỏi MainActor. Chuẩn bị thư mục có giới hạn chờ 45 giây; nếu OS chưa trả về thì giữ một slot cách ly, từ chối lượt chuẩn bị mới và bỏ kết quả muộn. Timeout/hủy chuẩn bị không cho phép worker chạy tiếp vào ghi file. Direct writer kiểm tra hạn 180 giây tại các điểm kiểm tra hiện có; vẫn đợi native I/O và rollback kết thúc trước khi nhả khóa, không giả lập việc hủy syscall. Xin và giữ quyền native trước commit cho cả ON/restore; writer dùng lại quyền đã cấp, kiểm tra device/inode và metadata local, không gọi lại native query. Giải phóng handle trên worker và từ chối root bị thay thế. UI hiện đúng bước target/access và thông báo nếu thao tác lâu hơn 15 giây. Kiểm thử timeout/cancel/late-result/retry và rollback filesystem được giữ trong regression macOS. Chưa xác nhận tái hiện trên iPhone gặp lỗi.

## Build 2.4 (49): Công tắc catalog độc lập và thông báo không lộ đường dẫn

Mỗi lần ON có journal local riêng, ghi đè file hiện tại theo Bundle ID/path trong gói, cho phép các chức năng trùng target. OFF không hỏi xác nhận; bỏ qua target thuộc giao dịch bật sau, còn target do chính lần bật này sở hữu được trả về snapshot trước lần bật. OFF AirLift chỉ đổi trạng thái yêu cầu vì engine không có API đọc backup. Giữ chế độ giao dịch nghiêm ngặt cho workspace cá nhân và bộ regression legacy riêng. UI lỗi/log không đưa đường dẫn ra ngoài. Kiểm thử mới dùng công tắc thực và temporary filesystem trên macOS.

## Build 2.4 (48): Ảnh riêng cho từng chức năng

Thẻ chức năng chỉ hiển thị image_url riêng từ server; không thay bằng ảnh danh mục hoặc phủ huy hiệu cố định. Đồng bộ tải ảnh chức năng trước danh mục và revalidate bytes kể cả URL không đổi. Ảnh thiếu/lỗi dùng biểu tượng ảnh trống. Thêm kiểm thử hai chức năng cùng danh mục và cập nhật tại cùng URL.

## Build 2.4 (47): Khôi phục lịch sử gói chưa gắn catalog

Sửa đường bật bị kẹt P03 khi package ID tải về đã có lịch sử local nhưng thiếu association với catalog hiện tại. Không tự nhận lại journal hoặc tạo baseline mới: UI mở bảng xác nhận hiện có cho receipt độc lập, xác minh snapshot/phiên trước restore, chỉ apply sau restore thành công. Không xóa backup hoặc thay core transaction. Regression luồng UI tăng lên 57 assertions.

## Build 2.4 (46): Ảnh chức năng từ server

Ưu tiên ảnh riêng từ catalog, dùng ảnh danh mục dự phòng; cache gắn với URL hiện tại, bỏ phản hồi cũ hoặc đã hủy. Tải ảnh nền không giữ luồng sync. Thêm kiểm thử các hàm Swift thật với transport và bộ giải mã ảnh cô lập. Backend và trang reset HWID được triển khai riêng trên VPS.

## Build 2.4 (45): Đồng bộ vòng đời thao tác và chẩn đoán tải

Đồng bộ tiến trình/task/cancel và mã lỗi DL của Astra; sửa đường retry sau OFF lỗi dùng bảng xác nhận hiện có. Giữ contract generic và các guard Auth/backup hiện tại. Xem [phạm vi và kết quả](docs/ASTRA_SYNC_20261121.md).

## Build 2.4 (44): Đồng bộ sửa lỗi Astra về thời gian grant và recovery ON/OFF

Đồng bộ kiểm tra thời gian phản hồi HTTPS bằng HTTP Date + uptime, và chặn bật lại khi lần OFF trước chưa khôi phục xong. Existing review sheet vẫn là đường xác nhận recovery. Xem [báo cáo đồng bộ Astra 17/11/2026](docs/ASTRA_SYNC_20261117.md).

## Build 2.4 (43): Đồng bộ package tổng quát với Auth

App khai báo hỗ trợ package tổng quát trong request sync đã ký, nhận manifest generic và xác minh các ứng dụng đích trong nội dung gói. Gói legacy vẫn tương thích. Xem [thay đổi và kiểm chứng](docs/GENERIC_PACKAGES_43.md).

## Build 2.4 (42): Hoàn tất đối chiếu và sửa các luồng còn thiếu

Sửa toàn bộ các điểm A01–A10 trong báo cáo so sánh build 41: recovery identity/download, binding OFF legacy, re-enable qua bảng xác nhận hiện có, exact lookup với hints cũ, directory-only verification, HWID fallback tương thích và text quyền mạng. Không thêm panel recovery hoặc đổi cấu hình Auth/engine. Xem [thay đổi và giới hạn kiểm chứng](docs/REFERENCE_PARITY_FIX_42.md).

## Build 2.4 (41): Áp dụng luồng tham chiếu

Ghép các sửa patch/restore từ source tham chiếu người dùng cung cấp: journal schema 3 có provenance bất biến, kiểm tra kích thước record đối xứng, final restore read-back, Bundle-ID lookup trước inode scan và kiểm bằng chứng target dưới grant mới. Giữ quét ban đầu không cần game, OFF lỗi vẫn OFF và không hiện lại khối recovery. Tên hiển thị/pairing cùng sản phẩm Xcode dùng Aimlock Hzz/AimlockHzz. Xem [phạm vi ghép source và tương thích](docs/ASTRA_REFERENCE_PORT_41.md).

## Build 2.4 (39): Bảo toàn patch và khôi phục

Build 39 bổ sung lịch sử fail-closed, giữ association/backup active, confirmation restore gắn với snapshot dữ liệu, intent theo auth revision và danh sách recovery local độc lập catalog. Ghi target dùng directory descriptor đã giữ; probe direct hoàn tất trước auto-run native. Bảng OS và thứ tự 3105 → worse_query → AirLift không đổi. Xem [thiết kế, phạm vi và giới hạn kiểm chứng](docs/PATCH_RESTORE_FIX_39.md).

## Source update 13/11/2026: cô lập engine và provenance

Đã sửa source để 3105/worse_query/AirLift dùng cùng policy, giới hạn entry point của từng engine, preparation theo Bundle ID và lưu engine/journal của giao dịch. Partial AirLift giữ trạng thái cần xử lý; legacy không rõ baseline giữ backup và không báo khôi phục gốc. Chưa phát hành IPA mới; version vẫn 2.4 (37). Xem [phạm vi và kiểm chứng](docs/ENGINE_ISOLATION_20261113.md).

## Build 2.4 (37): Khôi phục định danh thiết bị

Aimlock Hzz 2.4 (build 37) đóng gói bản sửa recovery sau cài lại/reset thiết bị: dùng lại khóa hợp lệ, hoàn tất recovery được admin cấp quyền và tiếp tục đúng bộ khóa đã lưu khi mất phản hồi đăng ký. Đồng bộ phiên bản trong Info.plist, hai cấu hình Xcode và artifact CI. Xem [phạm vi, kiểm thử và giới hạn triển khai](docs/IDENTITY_RECOVERY_FIX_20261112.md).

## Build 2.3 (36): Nâng cấp phiên bản Aimlock Hzz 2.3

Nâng cấp phiên bản chính thức lên Aimlock Hzz 2.3 (build 36). Đồng bộ toàn bộ các cập nhật định tuyến động cơ worse_query / 3105 / AirLift, tối ưu hóa lưu trữ định danh HWID và truy cập container game.

## Build 2.2 (35): HWID trước đăng nhập

Đã sửa lỗi nuốt lỗi đọc/lưu HWID thành chuỗi rỗng và luôn hướng dẫn mở khóa. Thêm bản dự phòng HWID công khai trong Application Support có Data Protection và loại khỏi backup; giữ nguyên khóa ký/giải mã trong Keychain. Đọc lại khi foreground/unlock, retry có giới hạn, báo mã HW01–HW06/OSStatus và cho sao chép thông tin lỗi. Giữ nguyên định tuyến engine build 34. Đã qua 38 kiểm tra mã Swift thực, 60 bài local; 7 bài chỉ chạy macOS được bỏ qua. Source đã được push lên GitHub; CI đang xác minh và đóng gói IPA build 35.

## Cập nhật 2.2 (34): định tuyến engine theo upstream

3105 được ưu tiên cho toàn bộ phạm vi upstream, cộng nhánh iOS 16 của Aimlock Hzz. Worse_query chỉ dùng từ 26.6.2 trong phạm vi được hỗ trợ, trừ các build 27 beta đã thuộc 3105. Các bản 18.x/26.x còn lại dùng AirLift + file pairing. Không tự đổi engine theo App Group. Xem [bảng và giới hạn kiểm chứng](docs/ENGINE_ROUTING_ASTRA_2_2.md).

# Aimlock Hzz — trạng thái tích hợp on-device AirLift

> Cập nhật 11/11/2026: source hiện ưu tiên worse_query khi OS và App Group cho
> phép. Phần dưới mô tả luồng AirLift dự phòng. Xem
> [rà soát worse_query/P06](docs/WORSE_QUERY_AUDIT_20261111.md) để biết các lỗi
> tích hợp đã sửa, yêu cầu bản ký và giới hạn kiểm chứng máy thật.

Aimlock Hzz dùng ứng dụng LocalDevVPN riêng cùng `AirliftFFI` để ghép đôi, kết nối dịch vụ thiết bị và ghi patch ngay trên iPhone. Aimlock Hzz không còn chứa packet-tunnel extension và không tự tạo cấu hình VPN.

## Thành phần đã tích hợp

| Thành phần | Trạng thái | Cách xác minh |
| --- | --- | --- |
| LocalDevVPN | Ứng dụng bên ngoài | Aimlock Hzz mở `localdevvpn://` và kiểm tra dịch vụ tại `10.7.0.1` |
| VPN tích hợp | Đã gỡ | Không còn `TunnelProv.appex`, target dependency hay quyền `packet-tunnel-provider` |
| RPPairing host | Đã tích hợp | `al_pairing_run_host` sinh identity, TXT record và PIN thật |
| Bonjour | Đã tích hợp | Chỉ publish `_remotepairing-pairable-host._tcp` với dữ liệu do RPPairing engine trả về |
| RSD/Lockdown | Đã tích hợp | Nhận diện route tới `10.7.0.1` qua interface tunnel thực tế, sau đó xác minh Lockdown `10.7.0.1:62078` |
| AFC + streaming zip + AirTraffic | Đã tích hợp | `al_exploit_run` bắt buộc xác nhận canary read-back trước khi `al_exploit_write_dir` chạy |
| Patch `.3105` | Đã nối vào router | Nhóm file theo container/thư mục rồi ghi từng batch qua AirTraffic khi bật AirLift |

## Luồng người dùng trên iOS 27+

1. Cài Aimlock Hzz và ứng dụng LocalDevVPN riêng.
2. Trong Aimlock Hzz, chọn **Pair trên máy** rồi **Bắt đầu phát sóng**.
3. Mở **Cài đặt → Quyền riêng tư & Bảo mật → Chế độ nhà phát triển**, chọn **Pair with Aimlock Hzz** và nhập PIN Aimlock Hzz hiển thị.
4. Mở LocalDevVPN, bật tunnel, trở lại Aimlock Hzz và bấm kiểm tra cho đến khi RSD/Lockdown sẵn sàng.
5. Bật **Sử dụng AirLift Engine toàn bộ**, chọn patch và áp dụng.
6. Aimlock Hzz chỉ báo thành công sau khi canary được đọc lại đúng byte và phiên ghi AirTraffic trả về thành công.

## Giới hạn phải giữ rõ

- Khả năng khai thác phụ thuộc đúng bản iOS. Theo upstream AirCard-iOS, iOS 27.2 beta 3 trở lên đã vá đường AirTraffic này.
- `AirliftFFI` hiện không xuất API đọc một file tùy ý. Vì vậy Aimlock Hzz có thể xác minh canary và phiên ghi, nhưng không thể đọc lại từng file patch nếu sandbox không cho phép truy cập trực tiếp.
- Vì không đọc được file gốc qua AirLift, Aimlock Hzz không giả vờ rằng có thể sao lưu/khôi phục patch AirLift. Nút áp dụng lại và khôi phục được chặn cho trạng thái này.
- Kiểm tra tĩnh trong workspace đã đạt; build/link và runtime vẫn phải được xác nhận bằng Xcode và iPhone thật.

Nguồn `AirliftFFI`: AirCard-iOS commit `40640c4d827aeab8d798285b57d24fcf6be070d0`, giấy phép MIT. Xem `THIRD_PARTY_NOTICES.md`.
