/* SPDX-License-Identifier: BSD-2-Clause-Patent */
/* Copyright (c) 2026, Leo Zhang. All rights reserved. */
/* Standalone userland subset of upstream Sm8750Sensors/SensorsPolicy.h: panel edge names and the display rotation policy
 * (ps_rotation_*) used by AutoRotate.c and pad-rotated. Integer only, no kernel or board headers. */
#ifndef SENSORS_POLICY_H
#define SENSORS_POLICY_H
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif

enum {PS_EDGE_NONE = -1, PS_EDGE_TOP = 0, PS_EDGE_LEFT = 1, PS_EDGE_BOTTOM = 2, PS_EDGE_RIGHT = 3};
const char *ps_edge_name(int edge);

typedef struct {
    uint16_t degrees[4];                 /* the rotation for each edge up (TOP, LEFT, BOTTOM, RIGHT): 0, 90, 180, 270 by default */
    uint32_t settle_ms;                  /* an edge must stay up this long (after SensorsOrient's own hold) */
    uint32_t min_interval_ms;            /* between two rotations */
} PsRotationConfig;
void ps_rotation_defaults(PsRotationConfig *c);
typedef struct {
    int rotation;                        /* degrees last asked for, -1 before the first */
    int edge;                            /* the edge seen last, and since when */
    uint64_t edge_since, changed_ms;
} PsRotation;
void ps_rotation_init(PsRotation *r);
int ps_rotation_step(PsRotation *r, const PsRotationConfig *c, int edge, int attached, int locked, uint64_t now_ms);

#ifdef __cplusplus
}
#endif
#endif
