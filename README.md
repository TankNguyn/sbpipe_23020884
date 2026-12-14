# `sbpipe` — Character Device Driver Hoạt Động Như Pipe (QEMU 11.1.0 ARM64)

Bài tập lớn cuối học phần môn **Lập trình điều khiển thiết bị**.  
Driver `sbpipe.ko` phát triển từ mô hình buffer ký tự thành pipe đa tiến trình/đa luồng an toàn với hai thiết bị độc lập `/dev/sbpipe0` và `/dev/sbpipe1`.

---

## 1. Cấu trúc thư mục

```text
BTL/
├── driver/
│   ├── sbpipe.c             # Mã nguồn kernel module sbpipe (hỗ trợ BUG_MODE demo lỗi)
│   └── Makefile             # Kbuild Makefile (native ARM64 hoặc cross-compile)
├── tests/
│   ├── test_sbpipe.c        # Bộ test C (pthreads, poll, sigaction, EFAULT, stress 65s)
│   └── Makefile             # Biên dịch test_sbpipe (-Wall -Wextra -Werror -pthread)
├── scripts/
│   ├── run_qemu.ps1         # Script khởi động QEMU 11.1.0 ARM64 virt trên Windows (SMP=4)
│   ├── run_qemu.sh          # Script khởi động QEMU ARM64 virt trên Linux/WSL (SMP=4)
│   └── verify_buggy.sh      # Script chứng minh bộ test phát hiện lỗi bỏ lock / ngủ giữ lock
├── docs/
│   └── TEST_CASES.md        # Đặc tả chi tiết TC-01..TC-16 & bảng đối chiếu yêu cầu
├── logs/                    # Thư mục tự tạo chứa log chạy test & dmesg (dùng cho phụ lục)
├── Makefile                 # Makefile tổng ở thư mục gốc
├── run_tests.sh             # Script duy nhất chạy toàn bộ bộ test & kiểm tra dmesg (exit 0 khi đạt)
└── README.md                # Tài liệu hướng dẫn biên dịch & chạy
```

---

## 2. Yêu cầu nền tảng (QEMU 11.1.0 — ARM64 `virt`, đa CPU)

- **Trình giả lập**: QEMU `11.1.0` (`qemu-system-aarch64` trên Windows hoặc Linux/WSL).
- **Máy ảo**: `-M virt -cpu cortex-a57 -smp 4 -m 2048` (bắt buộc **≥ 2 CPU**, không kiểm thử trên 1 CPU).
- **Cấu hình kernel debug trên QEMU** (để kiểm chứng mục *Tính đúng đắn* và `dmesg`):
  - Khuyến nghị bật trong `.config` của kernel: `CONFIG_PROVE_LOCKING=y`, `CONFIG_DEBUG_ATOMIC_SLEEP=y`, `CONFIG_DEBUG_MUTEXES=y`.
- **Trong máy ảo Linux ARM64**:
  - Cần có quyền `root` để `insmod`, `rmmod`, `dmesg`.
  - Nếu biên dịch trực tiếp bên trong QEMU: cần `gcc`, `make` và kernel headers (`/lib/modules/$(uname -r)/build`).
  - Nếu cross-compile từ máy host (WSL/Ubuntu): cần `aarch64-linux-gnu-gcc` và thư mục mã nguồn kernel đã build (`KDIR`).

---

## 3. Khởi động máy ảo QEMU 11.1.0

### Trên Windows (PowerShell)
```powershell
.\scripts\run_qemu.ps1 `
    -KernelImage "D:\path\to\Image" `
    -Rootfs "D:\path\to\rootfs.img" `
    -Cpus 4 `
    -MemoryMB 2048 `
    -SshPort 2222
```

### Trên Linux / WSL
```bash
KERNEL=/path/to/Image ROOTFS=/path/to/rootfs.img CPUS=4 ./scripts/run_qemu.sh
```

> Kiểm tra bên trong máy ảo QEMU sau khi đăng nhập:
> ```bash
> uname -r
> nproc        # phải >= 2 (ví dụ: 4)
> ```

---

## 4. Chép mã nguồn vào máy ảo QEMU

### Cách 1: Qua SSH/SCP (khi rootfs có chạy `sshd` và dùng `-SshPort 2222`)
Từ máy host (PowerShell hoặc WSL):
```bash
scp -P 2222 -r BTL root@127.0.0.1:/root/sbpipe_btl
```

### Cách 2: Gắn trực tiếp vào ảnh đĩa `rootfs.img` (nếu rootfs không có SSH)
Trên WSL/Linux (khi máy ảo QEMU **đang tắt**):
```bash
sudo mkdir -p /mnt/qemu_root
sudo mount -o loop /path/to/rootfs.img /mnt/qemu_root
sudo cp -r /mnt/d/Downloads/LTDKTB/BTL /mnt/qemu_root/root/sbpipe_btl
sudo umount /mnt/qemu_root
```

---

## 5. Hướng dẫn biên dịch (không cảnh báo)

### Cách A: Biên dịch trực tiếp bên trong máy ảo QEMU ARM64
```bash
cd /root/sbpipe_btl
make clean
make
```
Lệnh trên sẽ biên dịch:
- `driver/sbpipe.ko` (với `-Wall`, không có cảnh báo)
- `tests/test_sbpipe` (với `-Wall -Wextra -Werror -pthread`)

### Cách B: Cross-compile từ máy host (WSL / Ubuntu x86-64)
Đảm bảo đã cài toolchain (`sudo apt install gcc-aarch64-linux-gnu`) và trỏ `KDIR` tới thư mục kernel ARM64 đã build:
```bash
cd /mnt/d/Downloads/LTDKTB/BTL
make -C driver ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- KDIR=~/linux-5.15.163 clean all
make -C tests CC=aarch64-linux-gnu-gcc clean all
```
Sau đó chép toàn bộ thư mục vào QEMU và chạy `./run_tests.sh --no-build`.

---

## 6. Nạp / gỡ module thủ công

```bash
# Nạp với dung lượng mặc định (4096 byte mỗi thiết bị)
insmod driver/sbpipe.ko

# Hoặc chỉ định dung lượng buffer khác (ví dụ 512 byte)
insmod driver/sbpipe.ko capacity=512

# Kiểm tra thiết bị & log nạp
ls -l /dev/sbpipe0 /dev/sbpipe1
cat /sys/module/sbpipe/parameters/capacity
dmesg | tail -n 10

# Gỡ module (sẽ báo lỗi Device or resource busy nếu còn tiến trình mở /dev/sbpipe*)
rmmod sbpipe
```

---

## 7. Chạy toàn bộ bộ test

### Chạy đầy đủ (bao gồm stress test 4W+4R trong 65 giây, đạt chuẩn ≥ 60 giây)
```bash
cd /root/sbpipe_btl
chmod +x run_tests.sh scripts/verify_buggy.sh
./run_tests.sh
echo "Exit code: $?"
```
- Nếu đã cross-compile sẵn từ máy host:
  ```bash
  ./run_tests.sh --no-build
  ```
- Chạy nhanh để kiểm tra sơ bộ (stress test rút ngắn còn 5 giây — lưu ý khi nộp bài phải chạy bản đầy đủ 65 giây):
  ```bash
  ./run_tests.sh --quick
  ```

### Kết quả & Log cho phụ lục báo cáo
Sau khi `./run_tests.sh` kết thúc, toàn bộ log nguyên bản được lưu tự động tại:
- `logs/latest_test_run.log` (và `logs/test_run_<timestamp>.log`) — kết quả toàn bộ các test case `TC-01`..`TC-16`.
- `logs/latest_dmesg.log` (và `logs/dmesg_<timestamp>.log`) — toàn bộ nội dung `dmesg` phát sinh trong lần chạy test cuối cùng.

---

## 8. Kiểm chứng bộ test phát hiện được lỗi thật

Đề bài yêu cầu chạy bộ test trên phiên bản driver cố ý bỏ lock hoặc cố ý ngủ khi giữ lock và cho thấy có test thất bại. Chạy:
```bash
cd /root/sbpipe_btl
./scripts/verify_buggy.sh
```
Script sẽ lần lượt:
1. Biên dịch `driver/sbpipe.ko` với `BUG_MODE=nolock` (bỏ `mutex_lock`/`mutex_unlock`) và chạy `TC-08`, `TC-14` → phát hiện sai dữ liệu / trộn byte / mất gói tin.
2. Biên dịch `driver/sbpipe.ko` với `BUG_MODE=sleep_lock` (không nhả lock trước `wait_event_interruptible`) và chạy `TC-04` với timeout → phát hiện treo deadlock.
3. Biên dịch khôi phục lại `driver/sbpipe.ko` chuẩn (`BUG_MODE=none`) và lưu log tại `logs/buggy_demo.log`.

> Lưu ý: Nếu chạy phần demo `sleep_lock`, luồng trong nhân bị kẹt ở trạng thái `D` nên có thể cần `reboot` lại máy ảo QEMU nếu muốn gỡ module đang bị giữ tham chiếu.

---

## 9. Thiết kế đồng thời tóm tắt (tham khảo cho báo cáo)

- **Khóa bảo vệ**: Mỗi thiết bị (`struct sbpipe_dev`) dùng một `struct mutex lock` riêng để bảo vệ toàn bộ biến dùng chung (`buf`, `head`, `tail`, `count`, `readers`, `writers`), tách biệt hoàn toàn giữa `/dev/sbpipe0` và `/dev/sbpipe1`.
- **Lý do chọn `mutex` thay cho `spinlock`**:
  - `copy_to_user()` và `copy_from_user()` có thể phát sinh page fault và ngủ; việc gọi chúng khi giữ `spinlock` vi phạm quy tắc atomic context (`BUG: sleeping function called from invalid context`).
  - `mutex` cho phép giữ khóa an toàn trong khi sao chép dữ liệu với userspace (giữ cho toàn bộ thao tác kiểm tra + sao chép + cập nhật `head`/`tail`/`count` nguyên tử, kể cả với `write() <= 64` byte và hoàn tác không đổi buffer khi gặp `-EFAULT`), đồng thời **luôn gọi `mutex_unlock(&dev->lock)` trước khi ngủ trong `wait_event_interruptible()`**, và **khóa lại rồi kiểm tra lại điều kiện trong vòng `while`** sau khi tỉnh dậy.
- **Hai hàng đợi tách biệt**: `read_wq` đánh thức tiến trình đọc (khi `write()` thêm dữ liệu hoặc `release()` giảm `writers` về 0) và `write_wq` đánh thức tiến trình ghi (khi `read()` giải phóng chỗ trống).
- **Ghi chú kỹ thuật cho báo cáo**:
  - **Tương thích kernel ≥ 6.12 / 7.0**: `sbpipe_fops` không gán `.llseek = no_llseek` (vì `no_llseek` đã bị gỡ từ Linux 6.12); `stream_open()` trong `sbpipe_open()` xóa `FMODE_LSEEK` nên `lseek()` luôn trả `-ESPIPE` trên cả Linux 5.15 lẫn 6.12+/7.0.
  - **Trường hợp `capacity < 64`**: Khi cấu hình tham số `capacity < 64`, một lần `write()` kích thước ≤ 64 nhưng lớn hơn `capacity` không thể chứa trọn trong buffer nên driver hạ `need = 1` để tránh deadlock (tính nguyên tử tuyệt đối tới 64 byte áp dụng khi `capacity >= 64`, mặc định `4096`).
  - **Hành vi `poll()`**: `sbpipe_poll()` báo `EPOLLIN | EPOLLRDNORM` khi `count > 0` và `EPOLLOUT | EPOLLWRNORM` khi còn chỗ trống bất kể chế độ mở (`O_RDONLY`/`O_WRONLY`/`O_RDWR`), và báo `EPOLLHUP` cho đầu đọc khi không còn writer mở (`writers == 0`).
  - **Thư mục `logs/`**: Tự động được tạo sau khi bạn chạy `./run_tests.sh` thực tế trên máy ảo QEMU đa CPU để lấy log thô và `dmesg` đưa vào phụ lục báo cáo PDF.
