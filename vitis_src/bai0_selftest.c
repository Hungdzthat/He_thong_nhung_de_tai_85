#include "xparameters.h"
#include "xil_printf.h"
#include "xgpio.h"
#include "knn_ip.h"

#if defined(XPAR_KNN_IP_0_S_AXI_BASEADDR)
#define KNN_BASEADDR XPAR_KNN_IP_0_S_AXI_BASEADDR
#else
#define KNN_BASEADDR XPAR_KNN_IP_0_BASEADDR
#endif

static int check_case(const char *name, u8 got_pred, u8 exp_pred,
                      u16 got_d1, u16 exp_d1, u8 got_lat, u8 exp_lat)
{
    if (got_pred == exp_pred && got_d1 == exp_d1 && got_lat == exp_lat) {
        xil_printf("  [PASS] %-24s | pred=%u | d1=%4u | lat=%2u cyc\r\n",
                   name, got_pred, got_d1, got_lat);
        return 1;
    }
    xil_printf("  [FAIL] %-24s | pred=%u(exp %u) | d1=%u(exp %u) | lat=%u(exp %u)\r\n",
               name, got_pred, exp_pred, got_d1, exp_d1, got_lat, exp_lat);
    return 0;
}

int main(void)
{
    XGpio gpio_led_btn;
    XGpio gpio_rgb_sw;
    u32 res, md;
    u8 lat;
    int i, pass = 0, total = 7;

    XGpio_Initialize(&gpio_led_btn, XPAR_AXI_GPIO_0_DEVICE_ID);
    XGpio_SetDataDirection(&gpio_led_btn, 1, 0x00U);
    XGpio_SetDataDirection(&gpio_led_btn, 2, 0x0FU);

    XGpio_Initialize(&gpio_rgb_sw, XPAR_AXI_GPIO_1_DEVICE_ID);
    XGpio_SetDataDirection(&gpio_rgb_sw, 1, 0x000U);
    XGpio_SetDataDirection(&gpio_rgb_sw, 2, 0x0FU);

    xil_printf("\r\n============================================================\r\n");
    xil_printf("  DE 85 - BAI 0: SELF-TEST & CORNER CASES CHO knn_ip v1.0\r\n");
    xil_printf("  SV: Nguyen Manh Hung | MSSV: DT070122 | Base: 0x%08X\r\n", KNN_BASEADDR);
    xil_printf("============================================================\r\n");

    if (KNN_IP_Reg_SelfTest((void *)KNN_BASEADDR) == XST_SUCCESS) {
        pass++;
    }

    for (i = 0; i < 32; i++) {
        KNN_IP_LoadSample(KNN_BASEADDR, (u8)i, KNN_IP_PackFeatures(100, 100, 100, 100), 0U);
    }

    KNN_IP_LoadSample(KNN_BASEADDR, 0U, KNN_IP_PackFeatures(1, 0, 0, 0), 0U);
    KNN_IP_LoadSample(KNN_BASEADDR, 1U, KNN_IP_PackFeatures(2, 0, 0, 0), 1U);
    KNN_IP_LoadSample(KNN_BASEADDR, 2U, KNN_IP_PackFeatures(3, 0, 0, 0), 1U);

    KNN_IP_LoadSample(KNN_BASEADDR, 10U, KNN_IP_PackFeatures(-50, -50, -50, -50), 2U);
    KNN_IP_LoadSample(KNN_BASEADDR, 11U, KNN_IP_PackFeatures(-49, -50, -50, -50), 2U);
    KNN_IP_LoadSample(KNN_BASEADDR, 12U, KNN_IP_PackFeatures(-48, -50, -50, -50), 2U);

    KNN_IP_LoadSample(KNN_BASEADDR, 20U, KNN_IP_PackFeatures(51, 0, 0, 0), 2U);
    KNN_IP_LoadSample(KNN_BASEADDR, 21U, KNN_IP_PackFeatures(52, 0, 0, 0), 0U);
    KNN_IP_LoadSample(KNN_BASEADDR, 22U, KNN_IP_PackFeatures(53, 0, 0, 0), 1U);

    KNN_IP_LoadSample(KNN_BASEADDR, 31U, KNN_IP_PackFeatures(-128, -128, -128, -128), 2U);

    res = KNN_IP_Infer(KNN_BASEADDR, KNN_IP_PackFeatures(0, 0, 0, 0), 0U, 32U, &md, &lat);
    pass += check_case("Case2_k1_Nearest", KNN_RES_PRED(res), 0U, KNN_DIST_D1(md), 1U, lat, 35U);

    res = KNN_IP_Infer(KNN_BASEADDR, KNN_IP_PackFeatures(-50, -50, -50, -50), 1U, 32U, &md, &lat);
    pass += check_case("Case3_k3_Unanimous_3of3", KNN_RES_PRED(res), 2U, KNN_DIST_D1(md), 0U, lat, 35U);

    res = KNN_IP_Infer(KNN_BASEADDR, KNN_IP_PackFeatures(0, 0, 0, 0), 1U, 32U, &md, &lat);
    pass += check_case("Case4_k3_Majority_2of3", KNN_RES_PRED(res), 1U, KNN_DIST_D1(md), 1U, lat, 35U);

    res = KNN_IP_Infer(KNN_BASEADDR, KNN_IP_PackFeatures(50, 0, 0, 0), 1U, 32U, &md, &lat);
    pass += check_case("Case5_k3_TieBreak_111", KNN_RES_PRED(res), 2U, KNN_DIST_D1(md), 1U, lat, 35U);

    res = KNN_IP_Infer(KNN_BASEADDR, KNN_IP_PackFeatures(-128, -128, -128, -128), 0U, 32U, &md, &lat);
    pass += check_case("Case6A_Int8_MinBound_d0", KNN_RES_PRED(res), 2U, KNN_DIST_D1(md), 0U, lat, 35U);

    KNN_IP_LoadSample(KNN_BASEADDR, 0U, KNN_IP_PackFeatures(-128, -128, -128, -128), 1U);
    res = KNN_IP_Infer(KNN_BASEADDR, KNN_IP_PackFeatures(127, 127, 127, 127), 0U, 1U, &md, &lat);
    pass += check_case("Case6B_Int8_MaxDist_1020", KNN_RES_PRED(res), 1U, KNN_DIST_D1(md), 1020U, lat, 4U);

    xil_printf("------------------------------------------------------------\r\n");
    xil_printf("  KET QUA BAI 0: %d / %d PASS\r\n", pass, total);
    xil_printf("============================================================\r\n");

    if (pass == total) {
        XGpio_DiscreteWrite(&gpio_led_btn, 1, 0x0FU);
        XGpio_DiscreteWrite(&gpio_rgb_sw, 1, 0x002U);
    } else {
        XGpio_DiscreteWrite(&gpio_led_btn, 1, 0x05U);
        XGpio_DiscreteWrite(&gpio_rgb_sw, 1, 0x004U);
    }

    while (1) {
    }
    return 0;
}
