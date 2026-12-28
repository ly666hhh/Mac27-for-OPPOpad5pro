/* SPDX-License-Identifier: BSD-2-Clause-Patent */
/* Copyright (c) 2026, Leo Zhang. All rights reserved. */
/* Standalone userland subset of upstream Sm8750Sensors/SensorsPolicy.c: ps_edge_name and ps_rotation_* (verbatim logic). */
#include "SensorsPolicy.h"

const char *ps_edge_name(int edge)
{
    switch (edge) {
    case PS_EDGE_TOP: return "top";
    case PS_EDGE_LEFT: return "left";
    case PS_EDGE_BOTTOM: return "bottom";
    case PS_EDGE_RIGHT: return "right";
    }
    return "none";
}

void ps_rotation_defaults(PsRotationConfig *c)
{
    c->degrees[PS_EDGE_TOP] = 0;
    c->degrees[PS_EDGE_LEFT] = 90;
    c->degrees[PS_EDGE_BOTTOM] = 180;
    c->degrees[PS_EDGE_RIGHT] = 270;
    c->settle_ms = 600;
    c->min_interval_ms = 1000;
}

void ps_rotation_init(PsRotation *r)
{
    r->rotation = -1;
    r->edge = PS_EDGE_NONE;
    r->edge_since = r->changed_ms = 0;
}

int ps_rotation_step(PsRotation *r, const PsRotationConfig *c, int edge, int attached, int locked, uint64_t now_ms)
{
    if (attached) {
        r->edge = PS_EDGE_NONE;
        if (r->rotation == 0) return -1;
        r->rotation = 0;
        r->changed_ms = now_ms;
        return 0;
    }
    if (edge < PS_EDGE_TOP || edge > PS_EDGE_RIGHT) {r->edge = PS_EDGE_NONE; return -1;}
    if (edge != r->edge) {
        r->edge = edge;
        r->edge_since = now_ms;
        return -1;
    }
    if (locked || now_ms - r->edge_since < c->settle_ms) return -1;
    const int want = c->degrees[edge];
    if (want == r->rotation) return -1;
    if (r->rotation >= 0 && now_ms - r->changed_ms < c->min_interval_ms) return -1;
    r->rotation = want;
    r->changed_ms = now_ms;
    return want;
}
