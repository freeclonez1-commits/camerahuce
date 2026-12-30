# Hướng dẫn xuất file `.ipa` và cài CamGuide LUT lên iPhone từ Windows

Ứng dụng **CamGuide LUT** được thiết kế chuẩn iOS thuần (`SwiftUI + AVFoundation + CoreImage/Metal + CoreMotion`) và **không dùng bất kỳ quyền (entitlement) trả phí nào**, nên anh cài trực tiếp bằng **Apple ID miễn phí** 100% thành công.

---

## Bước 1: Đẩy code lên GitHub để lấy file `CamGuideLUT.ipa` (Miễn phí)

1. Đăng nhập vào [github.com](https://github.com) và bấm **New repository** (có thể để **Public** để dùng phút chạy GitHub Actions macOS hoàn toàn miễn phí không giới hạn).
2. Mở **PowerShell** tại thư mục dự án này (`c:\Users\ADMIN\Downloads\Ai Chat\CamGuideLUT`) và chạy:
   ```powershell
   git remote add origin https://github.com/<TEN_GITHUB_CUA_ANH>/<TEN_REPO>.git
   git push -u origin main
   ```
3. Mở tab **Actions** trên trang GitHub repository của anh:
   - Workflow **`Build iOS IPA (Unsigned for Sideloading)`** sẽ tự động chạy trên máy Mac cloud của GitHub (mất khoảng **2–3 phút** để vừa chạy bộ test vừa đóng gói file `.ipa`).
   - Khi hiện dấu tích xanh ✅, bấm vào lượt chạy đó → kéo xuống mục **Artifacts** → bấm tải **`CamGuideLUT-unsigned-ipa`** về máy Windows → giải nén file `.zip` ra sẽ có file **`CamGuideLUT.ipa`**.

---

## Bước 2: Cài `CamGuideLUT.ipa` vào iPhone trên Windows

Anh chọn **1 trong 2 cách** phổ biến nhất dưới đây:

### Cách A: Cài nhanh trong 2 phút bằng Sideloadly *(Đơn giản nhất lần đầu)*
1. Đảm bảo máy Windows đã cài **iTunes** và **iCloud** bản cài trực tiếp từ Apple (bản `.exe`, không phải bản Microsoft Store).
2. Tải và mở **Sideloadly** tại [sideloadly.io](https://sideloadly.io).
3. Cắm cáp nối iPhone với máy tính Windows (bấm **Tin cậy / Trust** trên màn hình iPhone).
4. Kéo thả file **`CamGuideLUT.ipa`** vào ô IPA của Sideloadly → nhập **Apple ID** của anh → bấm **Start**.
5. Khi cài xong, trên iPhone vào:
   - **Cài đặt (Settings) → Cài đặt chung (General) → Quản lý VPN & Thiết bị (VPN & Device Management)** → chọn email Apple ID của anh → bấm **Tin cậy (Trust)**.
   - Nếu iOS 16+ hỏi **Chế độ nhà phát triển (Developer Mode)**: vào **Cài đặt → Quyền riêng tư & Bảo mật → Chế độ nhà phát triển (Developer Mode)** → Bật lên và khởi động lại máy 1 lần duy nhất.
6. *Tự động gia hạn 7 ngày:* Tích chọn **Wi-Fi Sideloading / Auto Refresh** trong Sideloadly — khi iPhone và máy Windows cùng bắt chung Wi-Fi, Sideloadly tự ký lại ngầm mà **không mất bất kỳ file `.cube` hay cài đặt nào trong app**.

### Cách B: Dùng SideStore *(Tự gia hạn 7 ngày ngay trên iPhone, không cần bật máy tính)*
1. Cài **SideStore** lần đầu tiên từ Windows theo hướng dẫn chính thức tại [sidestore.io](https://sidestore.io).
2. Gửi file **`CamGuideLUT.ipa`** sang tệp (Files) trên iPhone (qua Zalo, AirDrop, iCloud Drive, hoặc Google Drive).
3. Mở app **SideStore** trên iPhone (bật StosVPN / WireGuard theo hướng dẫn của SideStore) → bấm dấu **`+`** ở tab **My Apps** → chọn **`CamGuideLUT.ipa`**.
4. Từ đó về sau, cứ vài ngày anh chỉ cần bấm nút **Refresh All** ngay trên iPhone (hoặc tạo Phím tắt tự động chạy hàng tuần), không cần mở máy tính Windows nữa.

---

## Mẹo sử dụng nhanh trên iPhone
- **Chọn bố cục & góc chuẩn:** Mở thanh **Bố cục** bên dưới để chọn khung (Chân dung, Đồ ăn/Cafe, Phong cảnh, Lưới, hoặc **Ảnh mẫu** lấy từ thư viện). Đưa máy đến khi viên thuốc góc ở trên cùng và vòng nút chụp chuyển sang **Xanh ngọc** (+ rung nhẹ) là đúng góc đẹp nhất.
- **Tắt riêng khóa góc cúi/ngửa:** Nếu anh muốn giữ khung vẽ trên màn hình nhưng tự do góc cúi/ngửa, chạm nhẹ vào viên thuốc góc độ ở thanh trên cùng để mở khóa (`🔓`).
- **Thêm màu `.cube` riêng:** Tải bất kỳ file `.cube` (kể cả LUT `65×65×65` của DaVinci Resolve) về ứng dụng **Tệp (Files)** trên iPhone → trong app mở mục **Màu LUT** → kéo sang phải bấm **`+ Nhập .cube`**. Nhấn giữ vào LUT đã nhập để đổi tên hoặc xóa.
