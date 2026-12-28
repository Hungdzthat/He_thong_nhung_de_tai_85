#include "knn_ip.h"
#include "xil_printf.h"

XStatus KNN_IP_Reg_SelfTest(void *baseaddr_p)
{
    u32 baseaddr = (u32)baseaddr_p;
    u32 rd;

    xil_printf("[KNN_IP_SelfTest] Testing R/W registers at 0x%08X...\r\n", baseaddr);

    KNN_IP_mWriteReg(baseaddr, KNN_IP_REG_LOAD_IDX, 0x00000015U);
    rd = KNN_IP_mReadReg(baseaddr, KNN_IP_REG_LOAD_IDX);
    if (rd != 0x00000015U) {
        xil_printf("  [FAIL] LOAD_IDX mismatch: got 0x%08X\r\n", rd);
        return XST_FAILURE;
    }

    KNN_IP_mWriteReg(baseaddr, KNN_IP_REG_LOAD_FEAT, 0xA55A1234U);
    rd = KNN_IP_mReadReg(baseaddr, KNN_IP_REG_LOAD_FEAT);
    if (rd != 0xA55A1234U) {
        xil_printf("  [FAIL] LOAD_FEAT mismatch: got 0x%08X\r\n", rd);
        return XST_FAILURE;
    }

    KNN_IP_mWriteReg(baseaddr, KNN_IP_REG_LOAD_LABEL, 0x00000002U);
    rd = KNN_IP_mReadReg(baseaddr, KNN_IP_REG_LOAD_LABEL);
    if (rd != 0x00000002U) {
        xil_printf("  [FAIL] LOAD_LABEL mismatch: got 0x%08X\r\n", rd);
        return XST_FAILURE;
    }

    KNN_IP_mWriteReg(baseaddr, KNN_IP_REG_QUERY_FEAT, 0x7F8001FFU);
    rd = KNN_IP_mReadReg(baseaddr, KNN_IP_REG_QUERY_FEAT);
    if (rd != 0x7F8001FFU) {
        xil_printf("  [FAIL] QUERY_FEAT mismatch: got 0x%08X\r\n", rd);
        return XST_FAILURE;
    }

    xil_printf("  [PASS] All R/W registers verified.\r\n");
    return XST_SUCCESS;
}
