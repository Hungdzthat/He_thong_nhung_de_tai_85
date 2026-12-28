#include "xparameters.h"
#include "xil_printf.h"
#include "xgpio.h"
#include "xtmrctr.h"
#include "sleep.h"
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

static u16 abs_diff_s8(s8 a, s8 b)
{
    int diff = (int)a - (int)b;
    return (u16)(diff < 0 ? -diff : diff);
}

static u8 knn_sw_predict(u32 query_packed, u8 k_mode, u16 *d1_out, u8 *idx1_out)
{
    u16 d1 = 2047U, d2 = 2047U, d3 = 2047U;
    u8 l1 = 0U, l2 = 0U, l3 = 0U, idx1 = 0U;
    s8 q0 = (s8)(query_packed & 0xFFU);
    s8 q1 = (s8)((query_packed >> 8) & 0xFFU);
    s8 q2 = (s8)((query_packed >> 16) & 0xFFU);
    s8 q3 = (s8)((query_packed >> 24) & 0xFFU);
    int i;

    for (i = 0; i < KNN_NUM_SAMPLES; i++) {
        u32 sp = KNN_TRAIN_PACKED[i];
        u16 dist = abs_diff_s8(q0, (s8)(sp & 0xFFU)) +
                   abs_diff_s8(q1, (s8)((sp >> 8) & 0xFFU)) +
                   abs_diff_s8(q2, (s8)((sp >> 16) & 0xFFU)) +
                   abs_diff_s8(q3, (s8)((sp >> 24) & 0xFFU));
        u8 lbl = KNN_TRAIN_LABEL[i];

        if (dist < d1) {
            d3 = d2; l3 = l2;
            d2 = d1; l2 = l1;
            d1 = dist; l1 = lbl; idx1 = (u8)i;
        } else if (dist < d2) {
            d3 = d2; l3 = l2;
            d2 = dist; l2 = lbl;
        } else if (dist < d3) {
            d3 = dist; l3 = lbl;
        }
    }

    if (d1_out != NULL) {
        *d1_out = d1;
    }
    if (idx1_out != NULL) {
        *idx1_out = idx1;
    }
    if (k_mode == 0U) {
        return l1;
    }
    return (l2 == l3) ? l2 : l1;
}

static void show_class_leds(XGpio *led_btn, XGpio *rgb_sw, u8 pred_cls, u8 k_mode)
{
    u32 led_val = (1U << (pred_cls & 0x03U)) | ((k_mode != 0U) ? 0x08U : 0x00U);
    u32 rgb_val = 0x001U;
    if (pred_cls == 1U) {
        rgb_val = 0x002U;
    } else if (pred_cls == 2U) {
        rgb_val = 0x004U;
    }
    XGpio_DiscreteWrite(led_btn, 1, led_val);
    XGpio_DiscreteWrite(rgb_sw, 1, rgb_val);
}

int main(void)
{
    XGpio gpio_led_btn, gpio_rgb_sw;
    XTmrCtr timer;
    int i, cm_k1[3][3] = {{0}}, cm_k3[3][3] = {{0}};
    int acc_k1 = 0, acc_k3 = 0;
    int match_hw_sw = 0, match_hw_py = 0;
    u32 t0, t1, hw_cyc_k1 = 0, hw_cyc_k3 = 0, sw_cyc_k1 = 0, sw_cyc_k3 = 0;
    u32 md, res;
    u8 lat = 0U, sw_pred, sw_idx1;
    u16 sw_d1;

    XGpio_Initialize(&gpio_led_btn, XPAR_AXI_GPIO_0_DEVICE_ID);
    XGpio_SetDataDirection(&gpio_led_btn, 1, 0x00U);
    XGpio_SetDataDirection(&gpio_led_btn, 2, 0x0FU);

    XGpio_Initialize(&gpio_rgb_sw, XPAR_AXI_GPIO_1_DEVICE_ID);
    XGpio_SetDataDirection(&gpio_rgb_sw, 1, 0x000U);
    XGpio_SetDataDirection(&gpio_rgb_sw, 2, 0x0FU);

    XTmrCtr_Initialize(&timer, XPAR_AXI_TIMER_0_DEVICE_ID);
    XTmrCtr_SetOptions(&timer, 0, XTC_AUTO_RELOAD_OPTION);
    XTmrCtr_Start(&timer, 0);

    xil_printf("\r\n================================================================\r\n");
    xil_printf("  DE 85 - BAI 1: BENCHMARK UCI IRIS (118 TEST) - IP vs C\r\n");
    xil_printf("  SV: Nguyen Manh Hung | MSSV: DT070122 | Clock: 100 MHz\r\n");
    xil_printf("================================================================\r\n");

    for (i = 0; i < KNN_NUM_SAMPLES; i++) {
        KNN_IP_LoadSample(KNN_BASEADDR, (u8)i, KNN_TRAIN_PACKED[i], KNN_TRAIN_LABEL[i]);
    }
    xil_printf("Da nap %d mau chuan UCI Iris (int8) vao BRAM cua knn_ip_0.\r\n\r\n", KNN_NUM_SAMPLES);

    t0 = XTmrCtr_GetValue(&timer, 0);
    for (i = 0; i < KNN_NUM_TESTS; i++) {
        res = KNN_IP_Infer(KNN_BASEADDR, KNN_TEST_PACKED[i], 0U, KNN_NUM_SAMPLES, &md, &lat);
        if (KNN_RES_PRED(res) == KNN_TEST_TRUE[i]) acc_k1++;
        cm_k1[KNN_TEST_TRUE[i]][KNN_RES_PRED(res)]++;
        if (KNN_RES_PRED(res) == KNN_TEST_GOLDEN_K1[i] &&
            KNN_DIST_D1(md) == KNN_TEST_GOLDEN_D1[i] &&
            KNN_RES_IDX1(res) == KNN_TEST_GOLDEN_IDX1[i]) {
            match_hw_py++;
        }
    }
    t1 = XTmrCtr_GetValue(&timer, 0);
    hw_cyc_k1 = t1 - t0;

    t0 = XTmrCtr_GetValue(&timer, 0);
    for (i = 0; i < KNN_NUM_TESTS; i++) {
        sw_pred = knn_sw_predict(KNN_TEST_PACKED[i], 0U, &sw_d1, &sw_idx1);
        if (sw_pred == KNN_TEST_GOLDEN_K1[i]) match_hw_sw++;
    }
    t1 = XTmrCtr_GetValue(&timer, 0);
    sw_cyc_k1 = t1 - t0;

    t0 = XTmrCtr_GetValue(&timer, 0);
    for (i = 0; i < KNN_NUM_TESTS; i++) {
        res = KNN_IP_Infer(KNN_BASEADDR, KNN_TEST_PACKED[i], 1U, KNN_NUM_SAMPLES, &md, &lat);
        if (KNN_RES_PRED(res) == KNN_TEST_TRUE[i]) acc_k3++;
        cm_k3[KNN_TEST_TRUE[i]][KNN_RES_PRED(res)]++;
        if (KNN_RES_PRED(res) == KNN_TEST_GOLDEN_K3[i]) match_hw_py++;
    }
    t1 = XTmrCtr_GetValue(&timer, 0);
    hw_cyc_k3 = t1 - t0;

    t0 = XTmrCtr_GetValue(&timer, 0);
    for (i = 0; i < KNN_NUM_TESTS; i++) {
        sw_pred = knn_sw_predict(KNN_TEST_PACKED[i], 1U, &sw_d1, &sw_idx1);
        if (sw_pred == KNN_TEST_GOLDEN_K3[i]) match_hw_sw++;
    }
    t1 = XTmrCtr_GetValue(&timer, 0);
    sw_cyc_k3 = t1 - t0;

    xil_printf("[1] DOI CHIEU CHINH XAC (IP vs Python Golden vs C):\r\n");
    xil_printf("    - IP vs Python Golden (k=1 & k=3): %d / %d (100%% = PASS)\r\n", match_hw_py, KNN_NUM_TESTS * 2);
    xil_printf("    - IP vs MicroBlaze C  (k=1 & k=3): %d / %d\r\n", match_hw_sw, KNN_NUM_TESTS * 2);
    xil_printf("    - Accuracy k=1: %d/%d (%d.%02d%%)\r\n", acc_k1, KNN_NUM_TESTS,
               (acc_k1 * 100) / KNN_NUM_TESTS, ((acc_k1 * 10000) / KNN_NUM_TESTS) % 100);
    xil_printf("    - Accuracy k=3: %d/%d (%d.%02d%%)\r\n\r\n", acc_k3, KNN_NUM_TESTS,
               (acc_k3 * 100) / KNN_NUM_TESTS, ((acc_k3 * 10000) / KNN_NUM_TESTS) % 100);

    xil_printf("[2] DO TOC DO BANG AXI TIMER (100 MHz, 10 ns/chu ky):\r\n");
    xil_printf("    - Loi knn_ip (hardware counter): %u chu ky / mau (%u ns @ 100MHz)\r\n", lat, (unsigned)lat * 10U);
    xil_printf("    - k=1 (118 mau): IP+AXI = %lu cyc (%lu/mau) | SW C = %lu cyc (%lu/mau) | Speedup = %lu.%02lux\r\n",
               (unsigned long)hw_cyc_k1, (unsigned long)(hw_cyc_k1 / KNN_NUM_TESTS),
               (unsigned long)sw_cyc_k1, (unsigned long)(sw_cyc_k1 / KNN_NUM_TESTS),
               (unsigned long)(sw_cyc_k1 / hw_cyc_k1),
               (unsigned long)(((sw_cyc_k1 * 100UL) / hw_cyc_k1) % 100UL));
    xil_printf("    - k=3 (118 mau): IP+AXI = %lu cyc (%lu/mau) | SW C = %lu cyc (%lu/mau) | Speedup = %lu.%02lux\r\n\r\n",
               (unsigned long)hw_cyc_k3, (unsigned long)(hw_cyc_k3 / KNN_NUM_TESTS),
               (unsigned long)sw_cyc_k3, (unsigned long)(sw_cyc_k3 / KNN_NUM_TESTS),
               (unsigned long)(sw_cyc_k3 / hw_cyc_k3),
               (unsigned long)(((sw_cyc_k3 * 100UL) / hw_cyc_k3) % 100UL));

    xil_printf("[3] MA TRAN NHAM LAN k=3 (True \\ Pred: Set / Ver / Vir):\r\n");
    for (i = 0; i < 3; i++) {
        xil_printf("    %-15s : %3d | %3d | %3d\r\n",
                   CLASS_NAMES[i], cm_k3[i][0], cm_k3[i][1], cm_k3[i][2]);
    }

    xil_printf("\r\n[DEMO KIT] Nhan BTN0 (mau ke), BTN1 (mau truoc), SW0 (0:k=1, 1:k=3)...\r\n");
    {
        int cur = 0;
        u32 btn_prev = 0U, sw_prev = 0xFFU;
        while (1) {
            u32 btn = XGpio_DiscreteRead(&gpio_led_btn, 2) & 0x0FU;
            u32 sw  = XGpio_DiscreteRead(&gpio_rgb_sw, 2) & 0x0FU;
            u32 pressed = btn & (~btn_prev);
            u8 km = (u8)(sw & 0x01U);

            if ((pressed & 0x01U) || (pressed & 0x02U) || (sw != sw_prev)) {
                if (pressed & 0x01U) cur = (cur + 1) % KNN_NUM_TESTS;
                if (pressed & 0x02U) cur = (cur + KNN_NUM_TESTS - 1) % KNN_NUM_TESTS;
                res = KNN_IP_Infer(KNN_BASEADDR, KNN_TEST_PACKED[cur], km, KNN_NUM_SAMPLES, &md, &lat);
                show_class_leds(&gpio_led_btn, &gpio_rgb_sw, KNN_RES_PRED(res), km);
                xil_printf("  Sample #%3d | k=%u | Pred=%u (%s) | True=%u | Top3=(%u,%u,%u) | d1=%u | lat=%u cyc\r\n",
                           cur, km ? 3U : 1U, KNN_RES_PRED(res), CLASS_NAMES[KNN_RES_PRED(res)],
                           KNN_TEST_TRUE[cur], KNN_RES_L1(res), KNN_RES_L2(res), KNN_RES_L3(res),
                           KNN_DIST_D1(md), lat);
                sw_prev = sw;
                usleep(20000);
            }
            btn_prev = btn;
            usleep(10000);
        }
    }
    return 0;
}
