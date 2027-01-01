# Known faults of `step()` in peclet.dem

Measured 1 January 2027 with the released packages 1.0.0 to 1.1.0 and with main (`13c8b33`). None of these faults gives an error
message. `step_hertz` has none of them. Lengths are in grain diameters d, and g = 10, so one time unit is 3.2 sqrt(d / g): 0.03 s for
grains of 1 mm. "Overlap" is the deepest one, `compute_overlaps()`; a sound bed stays below 0.05.

| your case | `step()` as it is | what to do |
|---|---|---|
| bed of equal grains at rest between walls | stands; main within 1 % of `step_hertz` in the test below, the releases 6 to 12 % too low | nothing on main; `step_hertz` where the packing of a release matters |
| heap, slope, collapse: any free surface that is not level (**under review since 1 January: faulty reference, do not use these numbers**) | stands too high with sleeping on (main 16 to 20 %, 1.1.0 20 to 27 %, 1.0.2 30 to 52 %); flows away slowly with sleeping off | `step_hertz` |
| grains of different size or weight that touch, under gravity | right only up to the ratios of section 2 | sleeping off within the range of section 2, level surface only; else `step_hertz` |
| gravity exactly zero, with friction | friction impulse 0.6 to 6 times the right one | gravity 1e-3 and `set_sleeping(False)`, or `step_hertz` |
| gravity exactly zero, no friction | right | nothing |

Deep beds (from about 30 layers) and dense flow in 1.1.0: see `docs/deep_beds.md` in peclet-dem.

## 1. Heaps, slopes, collapses

**Under review since 1 January 2027: the `step_hertz` reference of these runs was faulty (its floor ended, and the grains piled up there). Do not use the numbers on heaps, slopes and collapses, nor the statement that a heap creeps without end.**

576 equal spheres settle in a box of 8.85 by 8.85; then one wall is taken away. Mean height of the grains, mean of 3 starts
(`step_hertz`: 2 starts, with 1.1.0). Every solver starts from its own settled bed (3.3 to 3.8 high).

| friction | version | sleeping on, at rest | sleeping off, after 8 | 20 | 40 | 80 |
|---|---|---|---|---|---|---|
| 0.2 | **`step_hertz`** | | **1.23** | **1.22** | **1.22** | |
| | main | 1.42 | 1.17 | 0.94 | 0.69 | 0.50 |
| | 1.1.0 | 1.49 | 1.36 | 1.03 | 0.78 | 0.53 |
| | 1.0.2 | 1.86 | 1.42 | 1.08 | 0.80 | 0.53 |
| 0.5 | **`step_hertz`** | | **1.62** | **1.58** | **1.58** | |
| | main | 1.90 | 1.62 | 1.41 | 1.27 | 1.11 |
| | 1.1.0 | 2.00 | 1.72 | 1.37 | 1.17 | 1.04 |
| | 1.0.2 | 2.15 | 1.85 | 1.57 | 1.42 | 1.26 |
| 0.8 | **`step_hertz`** | | **1.84** | **1.77** | **1.76** | |
| | main | 2.04 | 1.82 | 1.71 | 1.64 | 1.62 |
| | 1.1.0 | 2.12 | 1.85 | 1.56 | 1.41 | 1.26 |
| | 1.0.2 | 2.29 | 2.00 | 1.79 | 1.66 | 1.51 |

- **Sleeping on** (the default under gravity): grains fall asleep before the slope has finished falling. The heap then stands still, too high.
- **Sleeping off:** the slope never stops. At friction 0.2 a single layer is left after 80 time units (0.50 is a grain lying on the floor).
- **The collapse itself**, up to 8 time units, sleeping off: main is within 5 % of `step_hertz` at all three frictions. 1.1.0 is 11 % too high at friction 0.2, 6 % at 0.5
  and right at 0.8; 1.0.2 is 15 %, 14 % and 9 % too high.
- A smaller time step does not help (main, friction 0.5, dt 0.01, 0.005, 0.0025; 2 starts for the smaller two): sleeping off 1.11, 1.07, 1.12 at 80; sleeping on
  1.90, 1.84, 1.75.
- The cause of the creep is not known yet.

### A level bed between four walls

The same bed with all four walls left in place, 80 time units more (`step_hertz` 40). Mean height before and after, 2 starts (`step_hertz` 1). Every bed settled with sleeping off.

| friction | version | sleeping on | median speed | sleeping off | median speed |
|---|---|---|---|---|---|
| 0.2 | **`step_hertz`** | | | **3.58, 3.58** | 0.002 |
| | main | 3.58, 3.58 | 0.000 | 3.58, 3.56 | 0.000 |
| | 1.1.0 | 3.32, 3.28 | 0.000 | 3.32, 3.30 | 0.44 to 0.49 |
| | 1.0.2 | 3.37, 3.37 | 0.000 | 3.37, 3.30 | 0.08 to 0.09 |
| 0.5 | **`step_hertz`** | | | **3.75, 3.75** | 0.002 |
| | main | 3.78, 3.76 | 0.000 | 3.78, 3.76 | 0.000 |
| | 1.1.0 | 3.34, 3.34 | 0.000 | 3.34, 3.30 | 0.23 |
| | 1.0.2 | 3.40, 3.40 | 0.000 | 3.40, 3.30 | 0.07 |

A level bed does not creep. On main it comes to rest, with sleeping on and off. In the releases with sleeping off the grains keep shaking and the bed packs a
little further, 1 to 4 %. The beds of the releases are too dense from the start; `docs/deep_beds.md` in peclet-dem has the heights for 10 to 60 layers.

## 2. Grains of different size or weight, under gravity

Two sizes of equal density (half of the places hold a large grain, the others a cube of small ones), 5 layers; or equal spheres of which
20 % are heavier, 10 layers. In a box, friction 0.3, 2 to 4 starts per entry. Overlap in diameters of a large grain; speed as the largest in the run
over that of a free fall from the top of the bed (sound: below 1).

| radius ratio | 1.1.0, sleeping on | 1.1.0, off | 1.0.2, sleeping on | 1.0.2, off |
|---|---|---|---|---|
| 1.5, 2 | overlap 0.01 to 0.02 | below 0.001 | 0.02 to 0.03 | below 0.001 |
| 2.5 | 0.04 to 0.06 | 0.004 | 0.01 to 0.03 | 0.001 |
| 3.3 | 0.03 to 0.06 | 0.008 | 0.01 to 0.02 | 0.002 |
| 3.7, 4.1 | 0.05 to 0.12 | 0.013 | not measured | not measured |
| 4.5 | 0.04 to 0.09, speed 3.1 | 0.015 | not measured | not measured |
| 5 | 0.06 to 0.19, speed 26 | 0.010 | 0.03 to 0.20, speed 43 | 0.003 |

| weight ratio | 1.1.0, sleeping on | 1.1.0, off | 1.0.2, sleeping on | 1.0.2, off |
|---|---|---|---|---|
| 1 (equal grains) | 0.03 to 0.13 | 0.003 | 0.02 to 0.03 | 0.002 |
| 3 | 0.05 to 0.09 | 0.006 | 0.02 to 0.03 | 0.002 |
| 5 | 0.10 to 0.17 | 0.011 | 0.02 to 0.08 | 0.003 |
| 10 | 0.43 to 0.74, grains leave the box | 0.028 | 0.07 to 0.15 | 0.004 |
| 20 | 0.48 to 0.68, the same | 0.17 | 0.07 to 0.10 | 0.008 |
| 30 | 0.06 to 0.96, the same | 0.15 | 0.24 to 0.30 | 0.011 |
| 50, 70 | 0.12 to 0.86, the same | 0.36 | not measured | not measured |
| 100 | 0.31 to 0.46, speed 3.5 | 0.13 | 0.48 to 0.99, speed 130, grains leave | 0.048 |

- 1.0.0 and 1.0.1 give the digits of 1.0.2 (radius ratios 3.3 and 5, weight ratios 30 and 100).
- With sleeping off the grains keep moving: mean speed 0.02 to 0.09 in 1.0.2 and 0.05 to 0.35 in 1.1.0 up to a radius ratio of 5 or 5 times the weight, more beyond.
- main, sleeping on: right up to a radius ratio of 4.5 and 70 times the weight; at a radius ratio of 5 one bed of 4 still blows up (speed 17), at 100 times the weight single
  grains can leave the box. See `docs/deep_beds.md` in peclet-dem.
- `step_hertz` (1.1.0; 3 starts each): radius ratio 5, 3 layers, and 10, 30 and 100 times the weight, 5 layers: at rest, overlap at most 0.012, no grain outside.

## 3. Friction at zero gravity

With gravity exactly zero `step()` applies friction to every pair on its contact list that approaches, in every step, whether it touches or not.

| test | right | gravity 0 | gravity 1e-3, sleeping off |
|---|---|---|---|
| two spheres, sliding impact, start gap 0.0005: friction impulse over its rigid-body value | 1 | 0.63 | 0.96 |
| the same, sphere on one 3.3 or 5 times as large | 1 | 0.61 | 0.94 |
| sticking impact | 1 | 1.00 | 1.00 |
| friction over mu times the normal impulse, start gap 0.0005, 0.0015, 0.0045 | 1 | 0.64, 1.28, 3.24 | 0.97, 0.94, 0.85 |
| start gap 0.0095 | 1 | 5.9 | 0.70 |
| cooling gas of 512 spheres, friction 0.3, e 0.9: energy of translation left at time 10 | | 0.049 to 0.058 | 0.068 to 0.076 |

The values below 1 in the last column at the larger gaps are right: the line between the centres has turned by the time of the touch, and the
ratio is taken along the old one. All releases from 1.0.0 to 1.1.0 and main give the same picture. Older releases were not run. Keep gravity times the length of the run small
against the speed of the grains.

## How to use `step_hertz` here

Walls as a distance field (`build_wall_sdf`), not planes; a small time step (5e-5 with a stiffness of 1e6 in these units); at least 100 steps per call.

## What was not measured

Sections 1 and 2 use spheres only. Section 1 was not run with 1.0.0 and 1.0.1. Not measured: moving walls (drums, where sleeping is off); several ranks; heaps of grains of different size.
