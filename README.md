# Thiết kế và kiểm chứng khối IP phân lớp k-NN trên FPGA Arty A7-35T

## Giới thiệu

Thiết kế và tích hợp khối Custom IP phân lớp k-NN (`knn_ip`) bằng ngôn ngữ VHDL giao tiếp qua bus AMBA AXI4-Lite với vi xử lý mềm MicroBlaze trên bo mạch Digilent Arty A7-35T. Hệ thống thực hiện phân lớp bộ dữ liệu UCI Iris bằng khoảng cách Manhattan trên số nguyên `int8`.

## Chức năng chính

- Lưu trữ 32 mẫu chuẩn trong bộ nhớ BRAM nội (`RAMB18E1`), không sử dụng khối DSP.
- Kiến trúc Pipeline 2 tầng kết hợp FSM 5 pha với độ trễ cố định 35 chu kỳ (350 ns ở 100 MHz).
- Hỗ trợ chế độ phân lớp `k = 1` và `k = 3` (bỏ phiếu đa số có xử lý hòa theo láng giềng gần nhất).
- Giao tiếp thanh ghi chuẩn AXI4-Lite (8 thanh ghi `0x00`..`0x1C`) và kiểm chứng 19 kịch bản bằng AXI VIP.
- Thực nghiệm trực tiếp trên bo mạch Arty A7-35T: kiểm tra thanh ghi, đo tốc độ bằng AXI Timer và tương tác qua UART / LED RGB / nút nhấn.

## Phần cứng và công cụ

- **FPGA:** Digilent Arty A7-35T (`xc7a35ticsg324-1L`).
- **Ngôn ngữ:** VHDL, SystemVerilog (Testbench), C (Vitis).
- **Công cụ:** AMD/Xilinx Vivado & Vitis IDE 2022.2.

## Cấu trúc mã nguồn

- `ip_repo/knn_ip_1_0`: Mã nguồn VHDL của Custom IP `knn_ip`, tệp đóng gói `component.xml` và trình điều khiển C.
- `project_De85_KnnIp.srcs`: Sơ đồ khối SoC (`sources_1`), testbench AXI VIP (`sim_1`) và tệp ràng buộc (`constrs_1`).
- `project_De85_KnnIp.xpr`: Tệp dự án Vivado 2022.2.
- `vitis_src`: Mã nguồn C cho 3 ứng dụng trên MicroBlaze (`bai0_selftest`, `bai1_benchmark`, `bai2_uart_demo`).
- `Bao_Cao_De85_KNN_IP_DT070122.pdf`: Báo cáo chi tiết đồ án.
