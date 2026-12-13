# PSP Pocket — dự án app iOS (.ipa)

> **Đây là mã nguồn để build ra file .ipa, không phải file .ipa dựng sẵn.** Tạo IPA cần Xcode trên macOS; mình không có công cụ đó nên chưa build hay chạy thử. Cách dưới đây dùng máy Mac miễn phí của GitHub, bạn không cần có Mac.

## Build IPA bằng GitHub (không cần Mac)
1. Tạo tài khoản GitHub, tạo repository mới (Private cũng được).
2. Tải **toàn bộ** nội dung thư mục này lên repository. Thư mục ẩn `.github` hay bị bỏ sót khi kéo thả: nếu repo chưa có `.github/workflows/build-ipa.yml`, chọn *Add file → Create new file*, gõ tên `.github/workflows/build-ipa.yml` và dán nội dung file `BUILD-IPA-WORKFLOW.yml`.
3. Vào tab **Actions → Build IPA (unsigned) → Run workflow**. Chờ khoảng 5–10 phút.
4. Mở lần chạy đã xong, tải artifact **PSPPocket-unsigned-ipa** → giải nén được `PSPPocket.ipa`.
5. Nếu bước build báo lỗi đỏ, mở log, chép phần lỗi gửi cho mình để sửa.

## Cài IPA lên iPhone
File IPA **chưa ký**, cần công cụ ký lại khi cài:
- **Sideloadly** (Windows/Mac) hoặc **AltStore**: đăng nhập Apple ID miễn phí, app dùng được 7 ngày rồi phải cài lại (tài khoản Developer trả phí: 1 năm).
- **TrollStore**: chỉ cho một số bản iOS nhất định, cài vĩnh viễn.

## App hoạt động thế nào
- Bọc `WKWebView` và nạp web trong thư mục `Web/` qua máy chủ HTTP nhỏ ở `127.0.0.1:47831` (cổng cố định để thư viện game và save được giữ giữa các lần mở).
- Máy chủ gắn header COOP/COEP để bật `SharedArrayBuffer` (đa luồng cho lõi PSP). Đường dẫn `/data/…` lấy lõi EmulatorJS từ CDN ở lần chạy đầu rồi lưu vào Caches, lần sau chạy offline. **Lần đầu cần có mạng.**
- Có sẵn: âm thanh không bị chặn, hộp thoại `confirm()` hoạt động, tự tải lại khi iOS thu hồi tiến trình web (app sẽ hiện thẻ “Game vừa bị văng” + Chơi tiếp), ẩn thanh trạng thái/home indicator, không tự khoá màn hình.

## Chưa kiểm chứng (hãy thử rồi báo mình)
- Chưa compile trên Xcode thật; có thể còn lỗi nhỏ khi build.
- Chưa xác nhận `crossOriginIsolated` bật được trong WKWebView trên máy bạn. Mở app → tab **Công cụ → Chạy chẩn đoán** để xem mục `crossOriginIsolated`. Nếu `false`, game PSP sẽ báo thiếu đa luồng (Game Boy/GBA vẫn chạy).
- Tải file bằng nút “Tải về” trong WKWebView bị hạn chế; app dùng bảng Chia sẻ của iOS để lưu file.

## RAM (tuỳ chọn, cần tài khoản Developer trả phí)
App native có thể xin quyền dùng nhiều RAM hơn Safari: thêm entitlement `com.apple.developer.kernel.increased-memory-limit = true` (và bật capability “Increased Memory Limit” cho App ID). Tài khoản miễn phí không dùng được entitlement này, nên mặc định mình **không** bật. Không đảm bảo hết văng, nhưng là cách nâng giới hạn RAM duy nhất cho app web.

## Cập nhật web trong app
Thay nội dung thư mục `Web/` bằng bản web mới (index.html, pako.min.js, manifest, icon…), commit rồi chạy lại workflow.
