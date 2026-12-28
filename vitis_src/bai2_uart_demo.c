#include "xparameters.h"
#include "xil_printf.h"
#include "xuartlite_l.h"
#include "xgpio.h"
#include "knn_ip.h"
#include "knn_dataset.h"

#if defined(XPAR_KNN_IP_0_S_AXI_BASEADDR)
#define KNN_BASEADDR XPAR_KNN_IP_0_S_AXI_BASEADDR
#else
#define KNN_BASEADDR XPAR_KNN_IP_0_BASEADDR
#endif

static const char *CLASS_NAMES[3] = {
    "Iris-setosa",
    "Iris-versicolor",
    "Iris-virginica"
};

static int read_int_uart(void)
{
    int val = 0, neg = 0, got = 0;
    u8 ch;
    while (1) {
        ch = XUartLite_RecvByte(XPAR_AXI_UARTLITE_0_BASEADDR);
        if (ch == '\r' || ch == '\n' || ch == ' ') {
            if (got) {
                xil_printf(" ");
                return neg ? -val : val;
            }
        } else if (ch == '-' && !got) {
            neg = 1;
            xil_printf("-");
        } else if (ch >= '0' && ch <= '9') {
            val = val * 10 + (int)(ch - '0');
            got = 1;
            xil_printf("%c", ch);
        }
    }
}

static s8 clamp_s8(int v)
{
    if (v < -127) return (s8)-127;
    if (v > 127) return (s8)127;
    return (s8)v;
}

static s8 quantize_mm_to_s8(int val_mm, int feat_idx)
{
    s32 val_x1000 = (s32)val_mm * 100;
    s32 num = (val_x1000 - KNN_FEAT_CENTER_X1000[feat_idx]) * 100;
    s32 den = KNN_FEAT_SCALE_X100000[feat_idx];
    s32 q;
    if (num >= 0) {
        q = (num + den / 2) / den;
    } else {
        q = (num - den / 2) / den;
    }
    return clamp_s8((int)q);
}

static void update_leds(XGpio *led_btn, XGpio *rgb_sw, u8 cls)
{
    u32 rgb = (cls == 0U) ? 0x001U : ((cls == 1U) ? 0x002U : 0x004U);
    XGpio_DiscreteWrite(led_btn, 1, (1U << (cls & 0x03U)));
    XGpio_DiscreteWrite(rgb_sw, 1, rgb);
}

static void run_and_print(XGpio *led_btn, XGpio *rgb_sw, u32 packed_q)
{
    u32 res1, res3, md1, md3;
    u8 lat1, lat3;

    res1 = KNN_IP_Infer(KNN_BASEADDR, packed_q, 0U, KNN_NUM_SAMPLES, &md1, &lat1);
    res3 = KNN_IP_Infer(KNN_BASEADDR, packed_q, 1U, KNN_NUM_SAMPLES, &md3, &lat3);

    xil_printf("\r\n  [KET QUA knn_ip_0] Query=0x%08X | Latency=%u cyc (%u ns @ 100MHz)\r\n",
               packed_q, lat3, (unsigned)lat3 * 10U);
    xil_printf("    - k=1: Pred = %u (%s) | Nearest BRAM idx=%u | d1=%u\r\n",
               KNN_RES_PRED(res1), CLASS_NAMES[KNN_RES_PRED(res1)],
               KNN_RES_IDX1(res1), KNN_DIST_D1(md1));
    xil_printf("    - k=3: Pred = %u (%s) | Top-3 labels=(%u,%u,%u) | d1=%u, d2=%u\r\n",
               KNN_RES_PRED(res3), CLASS_NAMES[KNN_RES_PRED(res3)],
               KNN_RES_L1(res3), KNN_RES_L2(res3), KNN_RES_L3(res3),
               KNN_DIST_D1(md3), KNN_DIST_D2(md3));
    update_leds(led_btn, rgb_sw, KNN_RES_PRED(res3));
}

int main(void)
{
    XGpio gpio_led_btn, gpio_rgb_sw;
    int i;
    u8 cmd;

    XGpio_Initialize(&gpio_led_btn, XPAR_AXI_GPIO_0_DEVICE_ID);
    XGpio_SetDataDirection(&gpio_led_btn, 1, 0x00U);
    XGpio_SetDataDirection(&gpio_led_btn, 2, 0x0FU);

    XGpio_Initialize(&gpio_rgb_sw, XPAR_AXI_GPIO_1_DEVICE_ID);
    XGpio_SetDataDirection(&gpio_rgb_sw, 1, 0x000U);
    XGpio_SetDataDirection(&gpio_rgb_sw, 2, 0x0FU);

    for (i = 0; i < KNN_NUM_SAMPLES; i++) {
        KNN_IP_LoadSample(KNN_BASEADDR, (u8)i, KNN_TRAIN_PACKED[i], KNN_TRAIN_LABEL[i]);
    }

    while (1) {
        xil_printf("\r\n============================================================\r\n");
        xil_printf("  DE 85 - BAI 2: MENU UART DEMO SUY LUAN k-NN (115200 bps)\r\n");
        xil_printf("  [1] Nhap 4 dac trung int8 (-127..127)\r\n");
        xil_printf("  [2] Nhap 4 kich thuoc hoa Iris don vi mm (vd: 51 35 14 2)\r\n");
        xil_printf("  [3] Chay thu mau test UCI Iris (0..117)\r\n");
        xil_printf("  [4] Xem 32 mau chuan dang luu trong BRAM\r\n");
        xil_printf("============================================================\r\n");
        xil_printf("Chon (1-4): ");
        cmd = XUartLite_RecvByte(XPAR_AXI_UARTLITE_0_BASEADDR);
        xil_printf("%c\r\n", cmd);

        if (cmd == '1') {
            int f0, f1, f2, f3;
            xil_printf("Nhap 4 so int8 (f0 f1 f2 f3): ");
            f0 = read_int_uart(); f1 = read_int_uart();
            f2 = read_int_uart(); f3 = read_int_uart();
            run_and_print(&gpio_led_btn, &gpio_rgb_sw,
                          KNN_IP_PackFeatures(clamp_s8(f0), clamp_s8(f1), clamp_s8(f2), clamp_s8(f3)));
        } else if (cmd == '2') {
            int m0, m1, m2, m3;
            s8 q0, q1, q2, q3;
            xil_printf("Nhap 4 so mm (SepalL SepalW PetalL PetalW, vd 51 35 14 2): ");
            m0 = read_int_uart(); m1 = read_int_uart();
            m2 = read_int_uart(); m3 = read_int_uart();
            q0 = quantize_mm_to_s8(m0, 0);
            q1 = quantize_mm_to_s8(m1, 1);
            q2 = quantize_mm_to_s8(m2, 2);
            q3 = quantize_mm_to_s8(m3, 3);
            xil_printf("\r\n  Luong tu hoa int8 -> (%d, %d, %d, %d)", q0, q1, q2, q3);
            run_and_print(&gpio_led_btn, &gpio_rgb_sw, KNN_IP_PackFeatures(q0, q1, q2, q3));
        } else if (cmd == '3') {
            int idx;
            xil_printf("Nhap chi so mau test (0..117): ");
            idx = read_int_uart();
            if (idx < 0 || idx >= KNN_NUM_TESTS) {
                xil_printf("\r\n  Chi so ngoai pham vi 0..117!\r\n");
            } else {
                xil_printf("\r\n  Mau test #%d | Nhan that: %u (%s)",
                           idx, KNN_TEST_TRUE[idx], CLASS_NAMES[KNN_TEST_TRUE[idx]]);
                run_and_print(&gpio_led_btn, &gpio_rgb_sw, KNN_TEST_PACKED[idx]);
            }
        } else if (cmd == '4') {
            xil_printf("  Idx | Label           | f0   f1   f2   f3 (int8)\r\n");
            for (i = 0; i < KNN_NUM_SAMPLES; i++) {
                u32 p = KNN_TRAIN_PACKED[i];
                xil_printf("  %2d  | %-15s | %4d %4d %4d %4d\r\n",
                           i, CLASS_NAMES[KNN_TRAIN_LABEL[i]],
                           (int)(s8)(p & 0xFFU),
                           (int)(s8)((p >> 8) & 0xFFU),
                           (int)(s8)((p >> 16) & 0xFFU),
                           (int)(s8)((p >> 24) & 0xFFU));
            }
        }
    }
    return 0;
}
