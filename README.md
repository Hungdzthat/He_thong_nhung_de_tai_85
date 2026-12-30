# Khối IP phân lớp k-NN (AXI4-Lite) trên FPGA Arty A7-35T

Đồ án môn Hệ thống nhúng (Học viện Kỹ thuật Mật mã, SV: Nguyễn Mạnh Hưng – `DT070122`, Lớp `L01`, GVHD: ThS. Nguyễn Thanh Ngọc) thiết kế khối tăng tốc phần cứng phân lớp k-NN (`knn_core`) bằng VHDL sử dụng khoảng cách Manhattan (`L1`) trên dữ liệu `int8`, đóng gói thành Custom IP chuẩn AXI4-Lite (`knn_ip v1.0`), kiểm chứng bằng AMD AXI Verification IP trên XSim và tích hợp vào SoC MicroBlaze (`100 MHz`) trên bo Digilent Arty A7-35T (`XC7A35T`).

[Đọc báo cáo 61 trang](docs/Bao_Cao_KNN_IP_FPGA_Arty_A7_35T.pdf) · [Mở dự án Vivado](vivado/project_De85_KnnIp.xpr) · [Custom IP UG1118](ip_repo/knn_ip_1_0/component.xml) · [Báo cáo định thời](reports/soc_timing_routed.rpt) · [Nhật ký XSim](results/xsim/knn_vip_sim.log)

## Cấu trúc thư mục

| Thư mục | Nội dung |
| :--- | :--- |
| [ip_repo/knn_ip_1_0/](ip_repo/knn_ip_1_0/) | Gói Custom IP `knn_ip v1.0`: mã VHDL ([knn_core.vhd](ip_repo/knn_ip_1_0/hdl/knn_core.vhd), [knn_ip_v1_0_S_AXI.vhd](ip_repo/knn_ip_1_0/hdl/knn_ip_v1_0_S_AXI.vhd), [knn_ip_v1_0.vhd](ip_repo/knn_ip_1_0/hdl/knn_ip_v1_0.vhd)), driver C Vitis ([knn_ip.h](ip_repo/knn_ip_1_0/drivers/knn_ip_v1_0/src/knn_ip.h), [knn_ip.c](ip_repo/knn_ip_1_0/drivers/knn_ip_v1_0/src/knn_ip.c), [knn_ip_selftest.c](ip_repo/knn_ip_1_0/drivers/knn_ip_v1_0/src/knn_ip_selftest.c), [Makefile](ip_repo/knn_ip_1_0/drivers/knn_ip_v1_0/src/Makefile)), `xgui` và [component.xml](ip_repo/knn_ip_1_0/component.xml) |
| [constrs/](constrs/) | Ràng buộc điện áp cấu hình Artix-7 ([cfgbvs.xdc](constrs/cfgbvs.xdc)) |
| [tb/](tb/) | Testbench SystemVerilog dùng AXI4-Lite VIP ([knn_ip_tb.sv](tb/knn_ip_tb.sv), [knn_iris_vectors.svh](tb/knn_iris_vectors.svh)) |
| [vitis_src/](vitis_src/) | Mã nguồn C trên MicroBlaze gồm [bai0_selftest.c](vitis_src/bai0_selftest.c), [bai1_benchmark.c](vitis_src/bai1_benchmark.c), [bai2_uart_demo.c](vitis_src/bai2_uart_demo.c) và bộ dữ liệu UCI Iris ([knn_dataset.h](vitis_src/knn_dataset.h)) |
| [vivado/](vivado/) | Tệp dự án Vivado 2022.2 ([project_De85_KnnIp.xpr](vivado/project_De85_KnnIp.xpr)) và sơ đồ khối SoC `design_1.bd` |
| [reports/](reports/) | 8 báo cáo Vivado sau định tuyến và tổng hợp IP ([Utilization](reports/soc_util_routed.rpt), [Hier Util](reports/soc_util_hier.rpt), [Timing sau Pipeline](reports/soc_timing_routed.rpt), [Timing trước Pipeline](reports/soc_timing_before_pipeline.rpt), [Power](reports/soc_power_routed.rpt), [DRC](reports/soc_drc_routed.rpt), [OOC Util](reports/knn_ip_ooc_util.rpt), [OOC Timing](reports/knn_ip_ooc_timing.rpt)) |
| [results/](results/) | [Nhật ký XSim AXI VIP (19/19 PASS)](results/xsim/knn_vip_sim.log), [7 ảnh chụp Vivado](results/vivado/) và [5 ảnh thực nghiệm Vitis & bo Arty A7-35T](results/hardware/) |
| [docs/](docs/) | Báo cáo môn Hệ thống nhúng hoàn chỉnh ([Bao_Cao_KNN_IP_FPGA_Arty_A7_35T.pdf](docs/Bao_Cao_KNN_IP_FPGA_Arty_A7_35T.pdf), 61 trang) |

## Bản đồ thanh ghi AXI4-Lite (`0x44A0_0000`)

| Offset | Thanh ghi | Quyền | Chức năng |
| :---: | :--- | :---: | :--- |
| `0x00` | `CTRL` | R/W | `[0]` `START` (tự xóa 1 chu kỳ), `[1]` `K_MODE` (`0`: `k=1`, `1`: `k=3`), `[2]` `WR_SAMPLE` (nạp BRAM), `[13:8]` `NUM_SAMPLES` (`1..32`) |
| `0x04` | `STATUS` | R | `[0]` `BUSY`, `[1]` `DONE`, `[7:4]` `FSM_STATE`, `[15:8]` `LATENCY_CYCLES` (`35` chu kỳ với 32 mẫu) |
| `0x08` | `LOAD_IDX` | R/W | `[4:0]` chỉ số ô nhớ mẫu trong BRAM (`0..31`) |
| `0x0C` | `LOAD_FEAT` | R/W | Gói 4 đặc trưng `int8` của mẫu chuẩn (`[7:0]` `f0` .. `[31:24]` `f3`) |
| `0x10` | `LOAD_LABEL` | R/W | `[3:0]` nhãn lớp của mẫu chuẩn (`0`: Setosa, `1`: Versicolor, `2`: Virginica) |
| `0x14` | `QUERY_FEAT` | R/W | Gói 4 đặc trưng `int8` của điểm truy vấn cần phân lớp |
| `0x18` | `RESULT` | R | `[3:0]` `PRED`, `[7:4]` `L1`, `[11:8]` `L2`, `[15:12]` `L3`, `[20:16]` `NEAREST_IDX` |
| `0x1C` | `MIN_DIST` | R | `[10:0]` `d1`, `[21:11]` `d2`, `[31:22]` `d3[9:0]` |

## Mô phỏng và nạp bo

1. Mở tệp [vivado/project_De85_KnnIp.xpr](vivado/project_De85_KnnIp.xpr) bằng Vivado 2022.2 (kho IP trỏ sẵn tới `ip_repo/` và ràng buộc `constrs/cfgbvs.xdc`).
2. Để mô phỏng độc lập Custom IP bằng AMD AXI4-Lite VIP, nối `axi_vip_0` (Master, AXI4-Lite) vào `knn_ip_0` tại `0x44A0_0000`, thêm hai tệp trong [tb/](tb/) vào `sim_1` rồi chạy `Run Behavioral Simulation` → `Run All (F3)` để kiểm tra `19/19` ca (`Case1..Case6B` và `12` ca UCI Iris).
3. Chạy `Generate Bitstream`, sau đó chọn `File → Export → Export Hardware` (tích `Include bitstream`) để xuất tệp `.xsa`.
4. Mở Vitis IDE 2022.2, tạo Platform từ `.xsa`, tạo ứng dụng C với mã nguồn trong [vitis_src/](vitis_src/), kết nối `Vitis Serial Terminal` (`115200 bps`, 8N1) rồi chạy `Launch Hardware` lên bo Arty A7-35T. Điều khiển trực tiếp bằng `BTN0/BTN1` (duyệt tiến/lùi `118` mẫu Iris trong `bai1_benchmark`), `SW0` (chọn `k=1` / `k=3`), menu UART `1–4` (`bai2_uart_demo`) và quan sát kết quả trên LED RGB `LD0` (Xanh dương: Setosa, Xanh lá: Versicolor, Đỏ: Virginica) cùng `LD4..LD7`.

## Kết quả

Sau đặt mạch và đi dây ở `100 MHz` trên `XC7A35T`, riêng khối `knn_ip_0` dùng `289 LUT` (`1,39%`), `399 FF` (`0,96%`), `1 RAMB18E1` và `0 DSP`; toàn hệ thống SoC MicroBlaze dùng `2.119 LUT` (`10,19%`), `2.150 FF` (`5,17%`), `16,5 BRAM` (`33,00%`) và `0 DSP`. Chèn thêm tầng Pipeline `21 FF` giúp cải thiện định thời từ `WNS = -1,674 ns` (`80` đường lỗi) lên `WNS = +0,785 ns`, `WHS = +0,038 ns`, `WPWS = +3,000 ns` (`0/6.775` đường lỗi), `0` lỗi DRC và công suất ước tính `0,197 W` (`Tj = 25,9 °C`). Mô phỏng AXI VIP trên XSim đạt `19/19 PASS` (`0` lỗi giao thức).

Trên bo mạch thật đo bằng `axi_timer_0` (`100 MHz`) qua `118` mẫu kiểm thử UCI Iris, lõi phần cứng luôn đạt độ trễ cố định `35` chu kỳ/mẫu (`350 ns`, nhanh gấp `256,83×` lõi thuần); tính cả chi phí giao tiếp AXI4-Lite, hệ thống đạt tăng tốc toàn trình `32,63×` (`k = 1`, độ chính xác `93,22%` – `110/118`) và `39,21×` (`k = 3`, độ chính xác `94,07%` – `111/118`, khớp `236/236` với mô hình đối chiếu Float32).
