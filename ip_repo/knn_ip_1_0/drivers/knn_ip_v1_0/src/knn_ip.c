#include "knn_ip.h"

u32 KNN_IP_PackFeatures(s8 f0, s8 f1, s8 f2, s8 f3)
{
    return (((u32)((u8)f3) << 24) |
            ((u32)((u8)f2) << 16) |
            ((u32)((u8)f1) << 8)  |
            ((u32)((u8)f0)));
}

void KNN_IP_LoadSample(u32 BaseAddress, u8 idx, u32 packed_feat, u8 label)
{
    u32 ctrl;
    KNN_IP_mWriteReg(BaseAddress, KNN_IP_REG_LOAD_IDX, (u32)(idx & 0x1FU));
    KNN_IP_mWriteReg(BaseAddress, KNN_IP_REG_LOAD_FEAT, packed_feat);
    KNN_IP_mWriteReg(BaseAddress, KNN_IP_REG_LOAD_LABEL, (u32)(label & 0x0FU));
    ctrl = KNN_IP_mReadReg(BaseAddress, KNN_IP_REG_CTRL);
    KNN_IP_mWriteReg(BaseAddress, KNN_IP_REG_CTRL, ctrl | KNN_CTRL_WR_SAMPLE_MASK);
}

u32 KNN_IP_Infer(u32 BaseAddress, u32 query_packed, u8 k_mode, u8 num_samples,
                 u32 *min_dist_out, u8 *lat_cycles_out)
{
    u32 ctrl = ((u32)(num_samples & 0x3FU) << KNN_CTRL_NUM_SHIFT) | KNN_CTRL_START_MASK;
    u32 status;

    if (k_mode != 0U) {
        ctrl |= KNN_CTRL_KMODE_K3_MASK;
    }

    KNN_IP_mWriteReg(BaseAddress, KNN_IP_REG_QUERY_FEAT, query_packed);
    KNN_IP_mWriteReg(BaseAddress, KNN_IP_REG_CTRL, ctrl);

    do {
        status = KNN_IP_mReadReg(BaseAddress, KNN_IP_REG_STATUS);
    } while ((status & KNN_STATUS_DONE_MASK) == 0U);

    if (min_dist_out != NULL) {
        *min_dist_out = KNN_IP_mReadReg(BaseAddress, KNN_IP_REG_MIN_DIST);
    }
    if (lat_cycles_out != NULL) {
        *lat_cycles_out = (u8)((status >> 8) & 0xFFU);
    }
    return KNN_IP_mReadReg(BaseAddress, KNN_IP_REG_RESULT);
}
