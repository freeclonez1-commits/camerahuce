# Thiết kế Ứng dụng iOS: Cam Guide & Live LUT (Chụp ảnh căn bố cục, góc độ & màu LUT thời gian thực)

- **Ngày:** 2026-12-30
- **Đối tượng sử dụng:** Ứng dụng cá nhân cài trực tiếp (sideload file `.ipa`) lên iPhone của anh chủ dự án, phát triển từ máy tính Windows.

---

## 1. Mục đích & Lý do xây dựng (Intent & Why)

Camera mặc định của iPhone chỉ cung cấp lưới 3×3 cơ bản và thiếu bộ màu phim/điện ảnh chuyên sâu; trong khi đó các ứng dụng chụp ảnh có khung hướng dẫn tạo dáng/bố cục hoặc hỗ trợ LUT `.cube` trên App Store đa phần khóa tính năng sau gói thuê bao hàng tháng và chứa nhiều tính năng thừa.

Mục tiêu của dự án là xây dựng một **ứng dụng iOS thuần (Native SwiftUI)** gọn nhẹ, mở lên là chụp ngay, giải quyết đúng 3 nhu cầu cốt lõi khi giơ máy lên ngắm:
1. **Có sẵn khung mẫu bố cục/dáng chụp (Template Overlays)** cho mọi thể loại (chân dung, đồ ăn/cafe, phong cảnh/kiến trúc, lưới chuẩn, và ảnh mẫu tự chọn) để chỉ việc ướm chủ thể khớp vào khung.
2. **Căn chuẩn góc máy theo từng độ (°)** bằng cảm biến chuyển động của iPhone (cả độ nghiêng ngang đường chân trời lẫn góc cúi/ngửa máy như 90° flatlay, 45° đồ ăn, 0° kiến trúc, +10° hack dáng), báo màu xanh và rung nhẹ khi vào đúng góc chuẩn.
3. **Xem trực tiếp màu LUT thời gian thực (Live 60fps 3D LUT)** ngay trên màn hình ngắm và áp đúng màu đó lên ảnh chụp độ phân giải đầy đủ, kèm khả năng tự nạp thêm file `.cube` từ bên ngoài.

---

## 2. Mục tiêu, Không nằm trong phạm vi & Điều cần tránh (Goals, Non-Goals, Anti-Goals)

### Mục tiêu (Goals)
- Khung ngắm camera thời gian thực mượt mà với màu LUT hiển thị trực tiếp (live preview) qua GPU (`CoreImage` + `MetalKit`), kết hợp luồng chụp ảnh ưu tiên chất lượng cảm biến tối đa như ứng dụng Camera gốc của Apple và giao diện cảm biến góc 60Hz không độ trễ.
- Tích hợp sẵn bộ sưu tập **Template bố cục đa thể loại** (vẽ vector sắc nét, chỉnh được độ mờ, lật trái/phải) + tính năng **Ghost Overlay** (chọn 1 ảnh bất kỳ từ thư viện làm bóng mờ để chụp theo).
- Hệ thống **Căn góc độ (°) theo thời gian thực** (`CoreMotion`) gắn với từng template, chống khóa trục (gimbal lock) từ góc đứng 0° đến góc cúi phẳng 90°.
- Đi kèm sẵn **8–9 bộ LUT màu đẹp** (Film, Nhật Bản, Đồ ăn/Cafe, Phong cảnh, Điện ảnh, Trắng đen) có thanh kéo cường độ `0%–100%`, đồng thời hỗ trợ **nhập file `.cube` chuẩn** lưu vĩnh viễn trong máy.
- Chụp ảnh độ phân giải gốc của cảm biến, lưu thẳng vào thư viện **Ảnh (Photos)** của iPhone (tùy chọn lưu kèm bản gốc chưa áp màu).
- Tự động build ra file `.ipa` không ký (unsigned `.ipa`) bằng **GitHub Actions (macOS runner)** từ máy Windows để cài qua **SideStore / AltStore / Sideloadly** bằng Apple ID miễn phí.

### Không nằm trong phạm vi (Non-Goals)
- Không làm quay video áp LUT hay chỉnh sửa hậu kỳ phức tạp (cắt ghép nhiều lớp, xóa vật thể AI).
- Không làm tài khoản đăng nhập, mạng xã hội, đồng bộ đám mây hay backend server.
- Không phát hành lên App Store công cộng.

### Điều cần tránh (Anti-Goals — Những thứ làm hỏng trải nghiệm dù kỹ thuật chạy được)
- **Không dùng quyền (Entitlements) yêu cầu Apple Developer trả phí** (như Push Notifications, iCloud CloudKit, App Groups đặc biệt) khiến SideStore/AltStore/Sideloadly không ký được bằng Apple ID miễn phí.
- **Không in đè (burn-in) khung lưới/template hay chữ số góc độ lên tấm ảnh lưu ra** — khung và thông số chỉ hiển thị trên màn hình ngắm; ảnh xuất ra phải sạch sẽ.
- **Không làm giao diện rối mắt che khuất khung ngắm** hoặc rung haptic liên tục gây khó chịu khi tay hơi rung ở ranh giới góc chuẩn.
- **Không làm mất các file `.cube` người dùng đã nạp** khi gia hạn chữ ký 7 ngày một lần (dữ liệu phải lưu trong `Documents/` của sandbox ứng dụng; gia hạn sideload giữ nguyên dữ liệu này).

---

## 3. Ràng buộc kỹ thuật & Môi trường (Constraints)

- **Máy phát triển:** Windows (không có Xcode cục bộ, không chạy được iOS Simulator tại máy).
- **Cơ chế build iOS:** Sử dụng `XcodeGen` (`project.yml`) để sinh `.xcodeproj` sạch sẽ trên máy ảo macOS của **GitHub Actions** (`macos-14` hoặc `macos-latest`), sau đó dùng `xcodebuild` xuất bản `Release` (`iphoneos`, `arm64`) không yêu cầu chứng chỉ (`CODE_SIGNING_REQUIRED=NO`), đóng gói thành cấu trúc `Payload/<AppName>.app` nén `.ipa` làm Artifact tải về.
- **Cài đặt trên thiết bị thật:** Cài qua SideStore / AltStore / Sideloadly bằng Apple ID miễn phí (hỗ trợ gia hạn 7 ngày không mất dữ liệu).
- **Phiên bản iOS mục tiêu:** **iOS 16.0 trở lên** (tương thích rộng với các đời iPhone hiện hành, hỗ trợ đầy đủ SwiftUI hiện đại, `PhotosPicker`, `MetalKit`).
- **Hướng giao diện:** Khóa khung giao diện chính ở chiều dọc (`Portrait`) như ứng dụng Camera gốc của Apple để bố cục nút bấm không bị nhảy loạn khi nghiêng máy 45°–90°; hỗ trợ chụp cả cầm dọc lẫn cầm ngang thông qua cảm biến gia tốc để ghi đúng hướng ảnh EXIF (và xoay nhẹ icon/template khi người dùng chuyển sang cầm máy ngang).

---

## 4. Các phương án kiến trúc đã cân nhắc (Approaches)

### Phương án 1: App iOS thuần — SwiftUI + AVFoundation + CoreImage/Metal + CoreMotion, build `.ipa` qua GitHub Actions *(ĐÃ CHỌN)*
- **Cách hoạt động:** Viết 100% bằng Swift. Luồng camera cấu hình chuẩn chụp ảnh (`sessionPreset = .photo`) đi qua `CIColorCubeWithColorSpace` trên GPU Metal hiển thị màu LUT trực tiếp không độ trễ; cảm biến góc đọc trực tiếp vector trọng lực 60Hz từ `CoreMotion`; giao diện điều khiển và khung vector vẽ bằng SwiftUI. GitHub Actions tự động sinh Xcode project và xuất file `.ipa`.
- **Ưu điểm:** Xem trực tiếp LUT `.cube` theo thời gian thực ngay lúc ngắm; giữ trọn chất lượng thuật toán nhiếp ảnh của iPhone (Deep Fusion / Smart HDR / độ phân giải cảm biến tối đa) và phơi sáng tốt trong quán cafe thiếu sáng; file `.ipa` siêu nhẹ (~3–5 MB); không phụ thuộc thư viện bên thứ ba.
- **Đánh đổi:** Không preview nóng trên Windows; mỗi bản cập nhật build trên GitHub Actions mất khoảng 2–3 phút.
- **Lý do chọn:** Anh chủ dự án ưu tiên chất lượng trải nghiệm app iOS thật và khả năng nhìn thấy màu LUT trực tiếp ngay khi giơ máy ngắm bố cục.

### Phương án 2: React Native + Expo (Expo Go + EAS Build / GitHub Actions) *(Không chọn)*
- **Cách hoạt động:** Code TypeScript trên Windows, test giao diện qua Expo Go, xuất `.ipa` về sau.
- **Đánh đổi & Lý do loại:** `expo-camera` không hỗ trợ áp 3D LUT `.cube` thời gian thực trên khung ngắm (phải chụp xong mới xử lý màu hoặc phải viết native plugin làm mất lợi thế Expo Go), dung lượng nặng (~40 MB).

---

## 5. Thiết kế chi tiết các thành phần (Detailed Design)

### 5.1. Bố cục màn hình chính (Viewfinder-First UI)
Màn hình chia làm 3 vùng gọn gàng trên nền tối (`#000000`), ưu tiên tối đa diện tích khung ngắm:

1. **Thanh trên cùng (Top Bar):**
   - Nút **Flash** (Tắt / Tự động / Bật).
   - Nút **Tỷ lệ khung hình** (`4:3` mặc định cảm biến, `16:9`, `1:1`).
   - **Chỉ báo Góc độ trực tiếp (Live Angle Pill)** ở chính giữa: hiển thị gọn ví dụ `Ngang 0° • Cúi 45°` (đổi viền và chữ sang **Xanh ngọc `#34C759`** khi đạt chuẩn).
   - Nút **Hẹn giờ** (Tắt / 3s / 10s) & nút **Cài đặt nhanh** (bật/tắt lưu kèm ảnh gốc, bật/tắt rung haptic, âm chụp).

2. **Vùng khung ngắm trung tâm (Camera Viewport):**
   - Lớp dưới cùng: `MTKView` hiển thị hình ảnh camera thời gian thực đã áp màu LUT hiện hành. Hỗ trợ chạm lấy nét + kéo thanh bù trừ sáng (EV `-2.0` đến `+2.0`), chụm 2 ngón để zoom mượt + nút chọn nhanh ống kính (`0.5x`, `1x`, `2x` tùy phần cứng máy).
   - Lớp giữa: **Khung Template Bố cục / Ghost Overlay** (vẽ vector nét mảnh có viền đổ bóng nhẹ để nổi rõ trên cả nền sáng lẫn nền tối). Kèm 2 nút nổi nhỏ gọn ở cạnh phải khung ngắm khi đang bật template: **Thanh kéo độ mờ (Opacity 15%–85%)** và nút **Lật khung (Flip ngang / Xoay góc xoắn ốc)**.
   - Lớp căn góc trực quan ở tâm khung ngắm:
     - **Khi chụp góc đứng / nghiêng (< 75°):** Thanh cân bằng chân trời mảnh ở tâm + thước chỉ góc cúi/ngửa bên cạnh, hiển thị vạch mục tiêu của template hiện tại (ví dụ mục tiêu `+10°` hoặc `45°`).
     - **Khi chụp cúi phẳng Flatlay (≥ 75° tiến tới 90°):** Tự động chuyển sang **Tâm ngắm chữ thập kép (Dual Crosshair)** — một dấu `+` cố định ở tâm và một dấu `+` di chuyển theo độ nghiêng; khi 2 dấu trùng khít tại 90° thì chuyển sang màu xanh lá.

3. **Vùng điều khiển dưới cùng (Bottom Controls):**
   - **Thanh gạt chế độ mở nhanh** gồm 2 bảng trượt gọn (chỉ mở tối đa 1 bảng tại một thời điểm để không che màn hình, bấm lại là thu gọn):
     - **Bảng Template Bố cục:** Chia 5 tab ngang (`Lưới`, `Chân dung`, `Đồ ăn`, `Phong cảnh`, `Ảnh mẫu`), bên dưới là hàng thẻ icon chọn nhanh template (có nút `Tắt khung`).
     - **Bảng Màu LUT:** Thanh kéo **Cường độ màu (`0%–100%`, mặc định `80%`)** + dải cuộn ngang các bộ LUT cài sẵn, các LUT người dùng tự nhập, và nút **`+ Nhập .cube`**.
   - **Hàng nút chụp chính:**
     - Trái: Ô xem nhanh ảnh vừa chụp (bấm vào mở màn hình xem lại ảnh vừa chụp + nút chia sẻ/xóa nhanh).
     - Giữa: **Nút Chụp (Shutter)** lớn, phản hồi haptic sắc nét (khi góc máy đang chuẩn xanh, vòng ngoài nút chụp cũng ánh viền xanh báo hiệu thời điểm vàng để bấm).
     - Phải: Nút **Đổi camera Trước / Sau**.

---

### 5.2. Danh mục Template Bố cục & Góc chuẩn đi kèm

Mỗi template gồm: `id`, `category`, `title` (tiếng Việt dễ hiểu), `tip` (1 dòng hướng dẫn ngắn hiện 2.5 giây khi chọn, ví dụ *"Đặt mũi chân chạm vạch dưới, hơi ngửa máy +10° để chân dài"*), `targetPitch` (khoảng góc cúi/ngửa khuyến nghị, hoặc `nil` nếu tự do), và hàm dựng hình vector theo kích thước khung ngắm.

| Nhóm | Danh sách Template cài sẵn | Góc máy mục tiêu (Pitch) |
|------|---------------------------|--------------------------|
| **1. Lưới chuẩn** | • Lưới 1/3 (Rule of Thirds)<br>• Tỷ lệ vàng (Phi Grid)<br>• Xoắn ốc Fibonacci (lật được 4 góc)<br>• Đối xứng tâm & Đường chéo | Tự do (chỉ căn đường chân trời `Roll = 0° ± 1.5°`) |
| **2. Chân dung / Người** | • Toàn thân hack dáng (khung dáng đứng + vạch đặt mũi chân sát đáy)<br>• Nửa người (khung đầu & vai đặt tại giao điểm 1/3 trên)<br>• Chân dung cận mặt (Headshot căn trục mắt ở 1/3 trên)<br>• Dáng ngồi cafe / bậc thang (bố cục chéo tam giác)<br>• Cặp đôi 2 người (khung cân đối 2 chủ thể) | • Toàn thân: Ngửa nhẹ `+6°` đến `+14°`<br>• Nửa người / Cận mặt: `-5°` đến `+8°`<br>• Dáng ngồi: `-10°` đến `+10°`<br>• Cặp đôi: `0°` đến `+10°` |
| **3. Đồ ăn / Cafe** | • Flatlay bàn ăn từ trên xuống (khung đĩa chính + ly/đĩa phụ tam giác)<br>• Góc 45° món chính (khung đĩa tiền cảnh + ly hậu cảnh)<br>• Ly cafe / Đồ uống (khung ly thẳng đứng tại trục giữa hoặc 1/3) | • Flatlay: Cúi phẳng `-87°` đến `-90°` (chế độ 2 dấu `+`)<br>• Góc 45°: Cúi `-38°` đến `-52°`<br>• Ly đồ uống: Cúi nhẹ `-10°` đến `-25°` |
| **4. Phong cảnh / Kiến trúc** | • Chân trời 1/3 dưới (lấy bầu trời rộng)<br>• Chân trời 1/3 trên (lấy tiền cảnh biển/đất)<br>• Đường dẫn 1 điểm tụ (con đường / hành lang hút vào tâm)<br>• Kiến trúc đối xứng đứng (căn thẳng các cột dọc không bị đổ) | • Kiến trúc đối xứng: Thẳng đứng `0° ± 3°`<br>• Phong cảnh khác: Tự do (`Roll = 0° ± 1.5°`) |
| **5. Ảnh mẫu (Ghost)** | • Chọn 1 ảnh từ thư viện iPhone (`PhotosPicker`) phủ mờ lên khung ngắm (kèm nút xóa/đổi ảnh mẫu) | Tự do (`Roll = 0° ± 1.5°`) |

*(Người dùng luôn có nút nhỏ trên thanh góc độ để bật/tắt ràng buộc góc Pitch của template nếu muốn giữ khung nhưng tự do góc cúi/ngửa).*

---

### 5.3. Toán học Cảm biến Căn góc (`CoreMotion`)
- Đọc `CMMotionManager` ở tần số `60Hz`, áp bộ lọc làm mượt bậc một (low-pass smoothing `alpha = 0.18`) để số độ hiển thị đằm, không nhảy loạn từng mili-giây.
- Tính trực tiếp từ vector trọng lực chuẩn hóa `(gx, gy, gz)` của `CMDeviceMotion.gravity` (trong hệ trục iPhone: `+Z` hướng từ màn hình ra phía người cầm, vector trọng lực hướng xuống tâm Trái Đất):
  - **Góc Cúi / Ngửa theo trục quang học ống kính (`pitchDegrees`):**
    - `opticalZ = isFrontCamera ? -gz : gz`
    - `pitchDegrees = asin(clamp(opticalZ, -1, 1)) * 180 / π`
    - Máy dựng thẳng đứng vuông góc mặt đất (`gz = 0`): `0°`.
    - Camera sau ngửa ống kính lên trời (màn hình chúc nhẹ xuống đất → `gz > 0`): số dương `+1° .. +90°` (hack dáng chân dài).
    - Camera sau cúi ống kính xuống bàn/mặt đất (màn hình ngửa lên trời → `gz < 0`): số âm `-1° .. -90°` (hiển thị thân thiện trên UI là `Cúi 45°`, `Phẳng 90°`, `Ngửa +10°`, `Thẳng 0°`).
  - **Góc Nghiêng Ngang (`rollDegrees`):**
    - Khi `|gz| < 0.88`: tính độ lệch so với trục cầm máy hiện tại (hỗ trợ cả cầm dọc `Portrait` lẫn xoay ngang `Landscape Left/Right`) bằng `atan2`, trả về `-45° .. +45°` trong đó `0°` là đường chân trời ngang tuyệt đối.
    - Khi `|gz| >= 0.88` (chế độ Flatlay nhìn thẳng xuống đất): dùng trực tiếp độ lệch `(gx, gy)` để điều khiển khoảng cách giữa 2 tâm chữ thập `+`; đạt chuẩn khi `sqrt(gx² + gy²) <= sin(2.5°)`.
- **Cơ chế chống rung lặp (Haptic Hysteresis):**
  - Đạt chuẩn khi `|roll| <= 1.5°` (và `pitch` nằm trong khoảng mục tiêu nếu đang bật).
  - Thoát trạng thái chuẩn chỉ khi lệch vượt `2.3°` (vùng đệm `0.8°`) kết hợp thời gian nghỉ tối thiểu `1.2 giây` giữa 2 lần rung `UIImpactFeedbackGenerator(style: .light)`.

---

### 5.4. Hệ thống LUT Màu thời gian thực & Bộ đọc file `.cube`
- **Cấu trúc dữ liệu LUT chuẩn:** Mỗi LUT được biểu diễn dưới dạng bảng tra 3 chiều `Float32` RGBA kích thước `N × N × N × 4` phần tử (mặc định `N = 33` cho các LUT cài sẵn), nạp vào bộ lọc `CIColorCubeWithColorSpace` với không gian màu `CGColorSpace(name: CGColorSpace.sRGB)`. Vì phần cứng CoreImage trên iOS giới hạn `inputCubeDimension <= 64`, nếu người dùng nhập file `.cube` có `N > 64` (ví dụ `LUT_3D_SIZE 65` xuất từ DaVinci Resolve), trình đọc sẽ tự động nội suy 3 chiều (trilinear resampling) về `64 × 64 × 64` ngay lúc nhập để đảm bảo tương thích 100%.
- **Pha trộn Cường độ (`intensity` từ `0.0` đến `1.0`):**
  - Nếu `intensity == 0` hoặc chọn màu `Gốc`: bỏ qua filter để tiết kiệm GPU.
  - Nếu `intensity == 1.0`: trả thẳng đầu ra `CIColorCubeWithColorSpace`.
  - Nếu `0 < intensity < 1.0`: trộn tuyến tính giữa ảnh gốc và ảnh đã qua LUT trên GPU (dùng `CIColorMatrix` / `CIBlendWithAlphaMask` hoặc `CIColorKernel` nội suy mượt ở 60fps).
- **9 Preset màu cài sẵn (sinh bằng hàm đường cong màu & ma trận điện ảnh chuẩn xác ngay khi khởi chạy hoặc đóng gói sẵn, không vướng bản quyền):**
  1. `Gốc` (Tự nhiên của iPhone)
  2. `Kodak Gold` (Ấm nắng vàng, hạt màu hoài cổ dịu, tôn da)
  3. `Fuji Classic` (Xanh lục trầm đặc trưng phim Nhật, hợp đường phố & cafe)
  4. `Tokyo Clean` (Sáng trong trẻo, shadow hơi xanh cyan mát, da trắng hồng)
  5. `Warm Foodie` (Tăng độ ấm cam-vàng & độ tách bạch chi tiết cho món ăn, đồ uống)
  6. `Velvia Landscape` (Trời xanh sâu, cây cỏ tươi tắn cho phong cảnh du lịch)
  7. `Cinema Teal & Orange` (Tương phản điện ảnh hiện đại)
  8. `Moody Cafe` (Tông nâu trầm ấm, giảm chói vùng sáng)
  9. `Mono Film B&W` (Đen trắng giàu chiều sâu kiểu Ilford HP5)
- **Trình đọc & Quản lý file `.cube` tự nạp:**
  - Người dùng bấm `+ Nhập .cube` → chọn file `.cube` từ ứng dụng Tệp (Files / iCloud Drive / tải từ Safari).
  - Parser đọc dòng lệnh `TITLE`, `LUT_3D_SIZE N`, `DOMAIN_MIN`, `DOMAIN_MAX`, bỏ qua dòng chú thích `#` và dòng trống, kiểm tra đủ `N³` bộ 3 số thực `R G B`, chuyển sang mảng `Float32` RGBA và lưu file gốc + cache nhị phân vào `Documents/CustomLUTs/` (tăng tốc mở app lần sau lên tức thì). Hỗ trợ nhấn giữ vào LUT tự nhập để đổi tên hoặc xóa.
  - Các thumbnail nhỏ trên thanh chọn LUT được render trực tiếp từ một ảnh mẫu thu nhỏ (hoặc khung hình camera thu nhỏ) áp từng LUT để nhìn thấy ngay sắc thái màu trước khi chọn.

---

### 5.5. Quy trình Chụp & Lưu ảnh
- Luồng `AVCaptureSession` dùng chế độ `.photo` (tương đương chế độ Ảnh của Camera gốc iOS: cảm biến cấp luồng ngắm 30fps để giữ khả năng phơi sáng tốt trong nhà/quán cafe, zoom mượt giữa các ống kính `0.5x / 1x / 2x` và giữ trọn thuật toán ảnh tĩnh chất lượng cao, trong khi GPU Metal và giao diện căn góc vẫn chạy ở 60Hz mượt tuyệt đối).
- Khi bấm chụp (hoặc hết đếm ngược hẹn giờ):
  1. Phát hiệu ứng chớp màn hình nhẹ + haptic chụp.
  2. `AVCapturePhotoOutput` chụp ảnh chất lượng cao nhất mà thiết bị hỗ trợ (`photoQualityPrioritization` tự động khớp với `photoOutput.maxPhotoQualityPrioritization` để không gây lỗi phần cứng, bật độ phân giải tối đa của định dạng cảm biến).
  3. Dựng `CIImage` đúng chiều xoay EXIF (`oriented(forExifOrientation:)`), áp chính xác bộ lọc `CIColorCubeWithColorSpace` và `intensity` đang chọn, cắt đúng tỷ lệ khung hình (`4:3`, `16:9`, hoặc `1:1`) khớp với những gì người dùng nhìn thấy trên màn hình ngắm.
  4. Xuất JPEG chất lượng cao (`0.95`) giữ nguyên metadata EXIF cơ bản và lưu vào thư viện Ảnh qua `PHPhotoLibrary`. Nếu người dùng bật tùy chọn *"Lưu kèm ảnh gốc"*, lưu thêm 1 bản chưa áp LUT.

---

### 5.6. Cấu trúc Dự án & Pipeline Build `.ipa` tự động trên GitHub Actions
- Sử dụng `project.yml` (`XcodeGen`) ở thư mục gốc để định nghĩa target iOS `CamGuideLUT`, bundle ID cá nhân (ví dụ `com.personal.camguidelut`), `INFOPLIST_KEY_NSCameraUsageDescription`, `INFOPLIST_KEY_NSPhotoLibraryAddUsageDescription`, `INFOPLIST_KEY_NSPhotoLibraryUsageDescription`, không khai báo bất kỳ entitlement trả phí nào.
- File `.github/workflows/build-ios-ipa.yml`:
  - Kích hoạt khi push lên nhánh `main` hoặc bấm `workflow_dispatch` thủ công trên web GitHub.
  - Chạy trên `macos-14` (hoặc `macos-latest`): cài/chạy `xcodegen generate` → chạy `xcodebuild build` cho `-sdk iphoneos -configuration Release -arch arm64 CODE_SIGN_IDENTITY="" CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO` → đóng gói `Payload/CamGuideLUT.app` thành `CamGuideLUT.ipa` → tải lên mục **Artifacts** (và tự tạo Release nếu gắn tag).
- Đi kèm hướng dẫn tiếng Việt từng bước (`HUONG_DAN_CAI_IPA.md`) chỉ rõ cách đẩy lên GitHub tải `.ipa` và cài qua **SideStore / Sideloadly** trên Windows trong 5 phút.

---

## 6. Các quyết định kỹ thuật mặc định đã chốt (Builder's Technical Calls)

Để anh không phải bận tâm các chi tiết hệ thống lặt vặt, em đã chốt sẵn các lựa chọn kỹ thuật tối ưu sau (anh có thể yêu cầu đổi bất kỳ mục nào nếu muốn):
1. **Ưu tiên chất lượng ảnh chụp (`.photo` pipeline giống Camera gốc iPhone):** Cảm biến chạy chế độ chụp ảnh chuẩn (khung ngắm cảm biến 30fps, GPU Metal áp LUT & thước căn góc hiển thị mượt 60Hz) để bảo toàn thuật toán xử lý ảnh cao nhất của iPhone, chuyển ống kính `0.5x / 1x / 2x` mượt và chụp trong quán cafe thiếu sáng không bị tối/nhiễu hạt.
2. **Tương thích mọi file `.cube` chuyên nghiệp:** Tự động nén nội suy các file LUT `65×65×65` (chuẩn DaVinci Resolve) về `64×64×64` khi nhập để vượt giới hạn phần cứng CoreImage của iOS mà mắt thường không phân biệt được sự khác biệt.
3. **Phiên bản hỗ trợ:** iOS 16.0 trở lên, khóa giao diện nút bấm ở chiều dọc cho đỡ nhảy loạn khi cúi máy 90°, nhưng tự xoay hướng ảnh lưu ra theo chiều cầm máy thực tế.
4. **Không gắn quyền trả phí:** Chỉ xin quyền Camera và Thư viện Ảnh cơ bản để cài 100% thành công qua SideStore / AltStore / Sideloadly bằng Apple ID miễn phí.

---

## 7. Những chi tiết để người lập trình chủ động quyết định (Left to the Builder)

- Cách tổ chức chi tiết các thư mục con trong `Sources/` (Models, Camera, LUT, Motion, Templates, Views) sao cho sạch, dễ bảo trì và tách biệt logic.
- Tọa độ đường cong Bezier cụ thể của từng hình vẽ vector template sao cho cân đối, thẩm mỹ trên các tỷ lệ `4:3`, `16:9`, `1:1`.
- Công thức toán học chi tiết của 8 LUT cài sẵn (miễn là phản ánh đúng tông màu mô tả và không gây bệt màu/cháy sáng).
- Màu sắc phụ trợ, kích thước chữ, hiệu ứng chuyển động (animation) của các bảng chọn SwiftUI theo phong cách iOS Camera hiện đại.
- Lựa chọn cụ thể bộ lọc CoreImage tối ưu nhất để pha trộn cường độ LUT (`CIColorKernel` hay `CIDissolveTransition` / `CIBlendWithMask`).
