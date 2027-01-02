# Known faults of `step()` in peclet.dem

Measured 1 and 2 January 2027 with the released packages 1.0.0 to 1.1.0 and with main (`13c8b33`). Section 1 was wrong in its first version (1 January) and has been measured again and checked independently. None of these faults gives an error
message. `step_hertz` does not have them, but it cannot do everything: read "Before you use `step_hertz`" first. Runs with periodic sides, with external forces, and coupled runs (peclet-coupling) cannot use it. In those call `set_sleeping(False)`: in the releases a settled bed otherwise ignores the gas (a drag of 1.5 weights lifts it by 0.1 instead of 2.5). Lengths are in grain diameters d, and g = 10, so one time unit is 3.2 sqrt(d / g): 0.03 s for
grains of 1 mm. "Overlap" is the deepest one, `compute_overlaps()`; a sound bed stays below 0.05 diameters (it returns a length, and counts walls too).

| your case | `step()` as it is | what to do |
|---|---|---|
| level bed of equal spheres with friction, at rest between walls | main: right (within 1 % of `step_hertz` in section 1; 5 % higher at 10 layers in `deep_beds.md`). Releases: up to 12 % too low; 1.1.0 with single overlaps up to 0.13 | nothing on main; `step_hertz` where the packing of a release matters |
| heap, slope, collapse: a free surface that is not level | main, sleeping on: freezes too early, 5 to 12 % too high on a rough floor, much more on a smooth one. Releases, sleeping on: grains pressed into each other, up to half a diameter; sleeping off: never at rest, sinks on and on | main: `set_sleeping(False)`. Releases: `step_hertz`. A heap that must stand also needs a rough floor or an end wall |
| grains of different size or weight that touch, under gravity | right only up to the ratios of section 2 | sleeping off within the range of section 2, level surface only; else `step_hertz` |
| gravity exactly zero, with friction | friction impulse 0.6 to 6 times the right one | gravity 1e-3 and `set_sleeping(False)` (not for beds of more than two or three layers pressed by external forces: ten layers are crushed in 1.1.0 and sink in 1.0.2), or `step_hertz` if there are no external forces |
| grains that slide under gravity, with friction: flows, drums, chutes; cubes and other bodies that touch at several points | too much friction (section 4): 0.3 acts like 0.34 to 0.51 in five layers of spheres in 1.1.0, 0.39 to 0.47 in 1.0.2, 0.31 to 0.35 on main before 2027-01-02 and 0.27 to 0.30 since (the floor can give 0.30); for a sliding cube like up to 0.39 in 1.1.0 and 0.43 on main, for a plate 0.48 and 0.56 | `step_hertz` |
| bed of cubes | releases: cubes up to 0.95 (1.1.0) or 0.28 (1.0.2) of a side inside a wall or each other; main 0.2 | `step_hertz` |
| periodic side, gravity, one rank | main before 2027-01-02, sleeping off: 30 layers end 0.9 to 1.3 too low, slopes creep; **repaired on main, 2027-01-02**. The releases have the same fault, but this repair alone brings no improvement there: their fault of deep beds is larger | older versions: walls instead of periodic sides |
| a box thinner than 2.05 times the largest grain diameter along a periodic side, with or without gravity | a contact across the side may not be solved at all: the grain is held in place, its velocity grows as in free fall. Below two diameters a pair can also touch directly and across the side, and both contacts share one stored impulse; one of 244 such beds slid away as a whole. Main says so once since 2027-01-02 | a longer side. `step_mpi` loses no contact, but its beds keep shaking |
| gravity exactly zero, no friction, nothing pressed by an external force | no fault known | nothing |
| a bed pressed by external forces only | crushed: 10 layers of spheres without friction overlap by 0.18 in 1.1.0 and on main, 0.05 in 1.0.2; with friction 0.3 by 0.04 to 0.06 | gravity instead of the force |

`set_solver_iterations` must be called: by default there are no velocity iterations, and the friction then means nothing. Deep beds (from about 30 layers) and dense flow in 1.1.0: see `docs/deep_beds.md` in peclet-dem. More: the
[fault table](audit-2026-12/CAPABILITIES.md).

| fault | since | measured in |
|---|---|---|
| sliding, too much friction | 0.4.0 (read in the code) | 1.0.2, 1.1.0, main |
| heaps | not known | 1.0.2, 1.1.0, main |
| grains of different size or weight | 0.5.0 (read) | 1.0.0 to 1.1.0, main |
| friction at zero gravity | 0.1.0 (read) | 1.0.0 to 1.1.0, main |
| periodic side | 0.4.0 (read) | 1.0.2, 1.1.0, main before 2027-01-02 |
| thin periodic box | not known | main |

1.0.0, 1.0.1 and 1.0.2 have the same solver code.

## Before you use `step_hertz`

What a script written for `step()` meets, in this order (1.0.2 and 1.1.0):
1. **Refused with a message:** periodic sides; walls by `add_plane`; more than four wall fields. Give the floor one field and each pair of opposite walls one.
2. **Not done, without a message:** walls by `add_analytic_wall` (the grains fall through), external forces and torques, the thermostat, growth. Main refuses them.
3. **The time step of `step()` explodes, without a message.** Call `set_hertz_material(0, 1e6, 0.25)` first; with diameter 1, mass 1 and g 10 a time step of 1e-4 is right (`sqrt(d / g)` times 3e-4). Do not use the default stiffness of 1e9: it needs a step so small that slow grains stand still, for lack of digits, also without a message.
4. **Calls of 16 steps or fewer never renew the list of contacts**, and grains fall through the floor: at least 100 steps per call.
5. **A wall has friction 0 and restitution 0** unless you say so: `build_wall_sdf(...).add_to(sim, restitution=0.3, friction=0.3)`. Its field must reach further than any grain gets, since its end acts as a wall.
6. Bodies much longer than wide that tumble freely turn wrong by up to 14 % in the releases. On several ranks (`step_hertz_mpi`): masses, materials and scales must not change between calls, and no rebalance (momentum 3 to 8 % off, or NaN).
7. **Keep the grains near the origin.** Positions are single precision, and with the small time step a slow grain moves by less than the last digit holds: at 30 diameters from the origin a grain of speed 0.03 runs 27 % too fast with a time step of 1e-4, at 100 it stands still,
   without a message. Speed times time step should stay above 1e-6 of the largest coordinate; what rests may do so anywhere.
8. `step_hertz` refuses periodic sides; `step_hertz_mpi` takes them, also on one rank. On main with `rebalance_every=0` (the default) a grain that drifts across the side is not taken back into the box, loses its contacts and falls, without a message: set `rebalance_every=1` and use calls of 500 to 1000 steps (16 of 16 runs right, one rank; not in the releases, where a rebalance has the fault of point 6).

It takes 3 to 9 times as long as `step()`.

## 1. Heaps, slopes, collapses

576 equal spheres settle in a box of 8.85 by 8.85; then one wall is taken away and the bed falls out into a channel of the same width. Heights are mean heights of the grains, the slope is that
of the heap in this narrow channel (no angle of repose of a wide heap).

### On a rough floor (a layer of fixed grains) a heap comes to rest

| friction | `step_hertz`, at rest | main, sleeping off | main, sleeping on (default) |
|---|---|---|---|
| 0.2 | 2.13, 19.6 degrees | +0.03 +- 0.02 | **+0.26 +- 0.02, 4.8 degrees steeper** |
| 0.5 | 2.30, 22.0 degrees | +0.08 +- 0.02 | **+0.12 +- 0.02, 2.8 degrees steeper** |
| 0.8 | 2.37, 23.6 degrees | +0.03 +- 0.02 | **+0.11 +- 0.03, 2.1 degrees steeper** |

Differences to `step_hertz` from one and the same settled bed, 4 to 6 starts. Friction moves the height only from 2.13 to 2.37, so 0.1 is much.

- **Main with sleeping off** comes to rest within 20 time units, about 2 % higher than `step_hertz`. Half the time step gives the same, in both solvers.
- **Main with sleeping on** freezes before the slope has finished falling.
- **Releases with sleeping off** do not come to rest: the grains keep shaking and the heap sinks. After 80 time units at friction 0.2, 0.5, 0.8: 1.90, 1.93, 1.93 (1.1.0) and 2.04, 2.10, 2.13 (1.0.2).
- **Releases with sleeping on** press grains into each other: deepest overlap at friction 0.5 0.17 to 0.49 diameters in 1.1.0 and 0.18 to 0.37 in 1.0.2 (main 0.000, `step_hertz` 0.01). Their heights mean nothing.

### On a smooth floor it keeps spreading

The bottom grains roll away, with `step_hertz` and with `step()` and sleeping off. Heights after 40 time units, sleeping off: `step_hertz` 0.66, 1.35, 1.64 at friction 0.2, 0.5, 0.8; main 0.69, 1.29, 1.62 (4 to 7 starts). At friction 0.5 main is 4 to 5 % lower, which is not explained; at
0.2 and 0.8 there is no difference beyond 0.03. It goes on for hundreds of time units, in steps with rests between; at friction 0.8 one of five heaps on main stood still from t = 160 to 640. This is the physics of smooth spheres on a smooth plane, no fault. **With sleeping on, the default, the heap freezes:** main stays at 1.42, 1.90, 2.04, which is 115, 41 and 25 % too high after 40 time units.
One common field for floor and side walls rounds the edge between them and keeps the lowest grains 0.1 to 0.2 off the wall. Our first reference had too short a floor.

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

A level bed does not creep. On main it keeps its height within 0.8 %, with sleeping on and off. In the releases with sleeping off the grains keep shaking and the bed packs a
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

**Repaired on main, 2 January.** The numbers below are those of 1.0.0 to 1.1.0 and of main before that date.

The advice for older versions, a gravity of 1e-3 and sleeping off, was also run for other shapes (1.0.2, 1.1.0 and main before the repair; 64 random impacts on a plane per shape, friction 0.1): impulse off by 5 to 8 % in the middle and at most 13 % for ellipsoids 2:1.4:1 and 4:1:1 and for cubes, at most 2 % for spheres. Bodies that stay in contact: a cube on a plane and a cube on a cube, pressed and pulled by an external force, feel 0.300 for 0.3 (30 cases per version). That is with a gravity of 1e-3; under a full gravity such bodies slide with too much friction, another fault (section 4). The advice is not for beds of more than two or three layers that are pressed by external forces (ten layers are crushed in 1.1.0 and sink in 1.0.2).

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

## 4. Sliding under gravity: too much friction

The limit of the friction counts the push of the overlap correction as if it were load. That push moves grains and carries no force, so the friction can exceed its coefficient times the normal force. In the code since 0.4.0 (July 2026), with every switch at its default and the iterations set (20 + 30 for single bodies, 12 + 8 for spheres). Friction felt, where 0.300 was set:

| largest of 30 runs (five time steps, three pulls) | main | 1.1.0 | 1.0.2 | `step_hertz` |
|---|---|---|---|---|
| cube on a plane | 0.42 | 0.39 | 0.30 | 0.30 |
| cube on a large cube | 0.43 | 0.38 | 0.32 | 0.30 |
| rod, along its axis | 0.51 | 0.36 | 0.31 | 0.30 |
| plate | 0.56 | 0.48 | 0.30 | 0.30 |
| one sphere that cannot turn | 0.30 | 0.30 | 0.30 | 0.30 |
| 5 layers of spheres sliding on a floor (4 runs of 2 pulls, main 8 runs, sleeping off, periodic sides) | before 2027-01-02 0.31 to 0.35, since 0.27 to 0.30 | 0.34 to 0.51 | 0.39 to 0.47 | |
| the same, spheres that cannot turn | 0.30 | 0.42 to 0.45 | 0.39 to 0.42 | |
| 15 layers, spheres that cannot turn | 0.30 | 0.50, 0.80 | 0.42, 0.44 | |

What five layers of ordinary spheres felt too much on main was the fault of periodic sides, repaired on 2027-01-02: that bed is periodic. Before it 0.314 to 0.351 in 16 of 16 pulls, now 0.268 to 0.296 with a time step of 0.01 and 0.301 to 0.304 with 0.0025 (the floor can give 0.300). Slope in a rotating drum, degrees, 3 starts (`step_hertz`: cubes 2 per release; 2572 spheres 2 starts with main; 829 spheres 3 starts, from `deep_beds.md`):

| drum | main | 1.1.0 | 1.0.2 | `step_hertz` |
|---|---|---|---|---|
| 100 cubes, friction 0.4 | 52 to 54 | 50 to 54 | 41 to 50 | 40 to 42 |
| 2572 spheres, friction 0.4, wall 0.2 | 39 to 40 | 44 to 45 | 44 | 38 |
| 829 spheres, friction 0.5 | | 40 to 41 | 42 to 43 | 39 |

A bed of cubes does worse than slide: ten layers under gravity do not come to rest in 1.1.0, with cubes up to 0.95 of a side inside the wall; in 1.0.2 they rest, with cubes up to 0.28 of a side inside each other.

**`step_hertz` is right in all of this** (friction 0.294 to 0.305, the bed of cubes at rest). For the cubes it took 4 to 7 times as long as `step`, on two threads against one. **Not a way out:** 1.0.2 instead of 1.1.0 (right for single bodies only, within 2 %, a cube on a cube 6 %); a gravity of 1e-3 with the weight given as an external force (right for single bodies and two or three layers; ten layers are crushed in 1.1.0 and sink in 1.0.2).
With sleeping on, a body that starts from rest and is pulled just above its friction can fall asleep and never start, in both releases and on main: `set_sleeping(False)`.

Not run: 1.0.0, 1.0.1 and older, the GPU, `step_mpi`.

## What was not measured

Sections 1 and 2 use spheres only. Section 1 was not run with 1.0.0 and 1.0.1, nor on a GPU, nor for wide heaps. Not measured: moving walls other than the drums of section 4; several ranks; heaps of grains of different size.
