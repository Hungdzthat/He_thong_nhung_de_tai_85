#ifndef KNN_IP_H
#define KNN_IP_H

#include "xil_types.h"
#include "xil_io.h"
#include "xstatus.h"

#define KNN_IP_REG_CTRL        0x00U
#define KNN_IP_REG_STATUS      0x04U
#define KNN_IP_REG_LOAD_IDX    0x08U
#define KNN_IP_REG_LOAD_FEAT   0x0CU
#define KNN_IP_REG_LOAD_LABEL  0x10U
#define KNN_IP_REG_QUERY_FEAT  0x14U
#define KNN_IP_REG_RESULT      0x18U
#define KNN_IP_REG_MIN_DIST    0x1CU

#define KNN_CTRL_START_MASK       0x00000001U
#define KNN_CTRL_KMODE_K3_MASK    0x00000002U
#define KNN_CTRL_WR_SAMPLE_MASK   0x00000004U
#define KNN_CTRL_NUM_SHIFT        8U

#define KNN_STATUS_BUSY_MASK      0x00000001U
#define KNN_STATUS_DONE_MASK      0x00000002U

#define KNN_RES_PRED(r)           ((u8)((r) & 0x0FU))
#define KNN_RES_L1(r)             ((u8)(((r) >> 4) & 0x0FU))
#define KNN_RES_L2(r)             ((u8)(((r) >> 8) & 0x0FU))
#define KNN_RES_L3(r)             ((u8)(((r) >> 12) & 0x0FU))
#define KNN_RES_IDX1(r)           ((u8)(((r) >> 16) & 0x1FU))

#define KNN_DIST_D1(r)            ((u16)((r) & 0x7FFU))
#define KNN_DIST_D2(r)            ((u16)(((r) >> 11) & 0x7FFU))

#define KNN_IP_mWriteReg(BaseAddress, RegOffset, Data) \
    Xil_Out32((BaseAddress) + (RegOffset), (u32)(Data))

#define KNN_IP_mReadReg(BaseAddress, RegOffset) \
    Xil_In32((BaseAddress) + (RegOffset))

u32 KNN_IP_PackFeatures(s8 f0, s8 f1, s8 f2, s8 f3);
void KNN_IP_LoadSample(u32 BaseAddress, u8 idx, u32 packed_feat, u8 label);
u32 KNN_IP_Infer(u32 BaseAddress, u32 query_packed, u8 k_mode, u8 num_samples, u32 *min_dist_out, u8 *lat_cycles_out);
XStatus KNN_IP_Reg_SelfTest(void *baseaddr_p);

#endif
