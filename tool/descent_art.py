"""Render the shaft and its machinery. blender -b --python tool/descent_art.py -- OUTPUT."""

from math import cos, pi, sin
from pathlib import Path
from random import Random
import sys

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from expedition_art import area, block, camera, line, plate, render, ring, rock, rod, surface


OUT = Path(sys.argv[sys.argv.index('--') + 1])
OUT.mkdir(parents=True, exist_ok=True)


def setup(transparent=False):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 14
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 4
    scene.render.film_transparent = transparent
    scene.render.image_settings.color_mode = 'RGBA'
    scene.view_settings.view_transform = 'AgX'
    scene.world = bpy.data.worlds.new('Shaft atmosphere')
    scene.world.use_nodes = True
    scene.world.node_tree.nodes.get('Background').inputs[0].default_value = (.12, .21, .24, 1)
    scene.world.node_tree.nodes.get('Background').inputs[1].default_value = .48
    iron = surface('Oiled iron', (.078, .101, .105), .62)
    copper = surface('Oxidized copper', (.59, .25, .071), .55)
    bone = surface('Ivory ceramic', (.68, .65, .49), .23)
    jade = surface('Cold discharge', (.12, .89, .72), .2, 3.1)
    lava = surface('Furnace light', (1, .29, .055), .1, 4.5)
    shale = surface('Shale', (.091, .112, .122), .18)
    return iron, copper, bone, jade, lava, shale


def shaft(board=False):
    iron, copper, bone, jade, lava, shale = setup()
    rng = Random(247)
    if board:
        camera((0, -11.8, 11.0), (0, 2.0, -.75), 14.2)
        focus = 0
    else:
        camera((-.8, -13, 5.4), (.2, 2.4, 1.75), 15.5)
        focus = 3.3
    area((-3, -3, 7), (focus, 1, 0), 1200, (.48, .76, 1), 6)
    area((focus+3, 2, 4), (focus, 1, 0), 1200, (.16, 1, .74), 4)
    area((focus-2, -2, .5), (focus, 1, 0), 630, (1, .29, .07), 3)
    block((0, 5, -1.88), (42, 35, 1), shale)
    for side in (-1, 1):
        for depth in range(8):
            y = 1.9 * depth - 1
            x = side * (6.35 + .44 * depth)
            for tier in range(3):
                z = 1.3 + 2.1 * tier
                scale = rng.uniform(.9, 1.5)
                rock((x + rng.uniform(-.8, .9), y, z), (scale, 1.45, 1.85), shale,
                     (.15, rng.uniform(-.18, .28), rng.random()), 2)
            for z in (-.8, 1.4, 3.78):
                block((x, y, z), (.88, 1.82, .21), iron)
                block((x-side*.43, y, z+.27), (.09, 1.74, .09), copper)
            rod((x, y, -.9), (x, y, 5.5), .15, iron, 6)
            if depth % 2 == 0:
                block((x-side*.52, y, 1.23), (.15, .55, .22), lava)
        for depth in range(13):
            y = -4 + .82 * depth
            block((side * 1.07, y, -1.16), (5.9, .78, .25), iron, .018 * sin(depth))
            block((side * 2.54, y, -1.018), (.11, .79, .017), copper)
            block((side * 3.96, y, -1.018), (.07, .79, .017), shale)
    for x in (-3.4, -1.24, 1.24, 3.4):
        for dx in (-.32, .32):
            block((x + dx, 1.5, -.924), (.063, 13, .09), copper)
    for depth in range(9):
        y = (depth-3) * 1.5
        for x in (-5., 5.):
            rock((x + rng.random(), y, -.88), (.50, .30, .24), shale, (0,.18,depth))
    if not board:
        for i in range(19):
            x = -12 + i * 1.4
            height = rng.uniform(5.3, 8.1)
            block((x, 12.2, height/2-1.38), (1.38, 1.4, height), shale, .06*sin(i), .16)
            if i % 3 == 0:
                rod((x, 10.0, -1.3),(x+.3, 10.0, 5.9), .23, iron, 8)
                block((x, 9.70, 2.3), (.14, .11, .63), lava)
        for z in (.32, 1.86, 5.28):
            block((0, 10.7, z), (28, .48, .14), copper)
        for y in (5.75, 7.95):
            for x in (-3.9, 6.2):
                block((x, y, 2.75), (.42, .64, 8.2), iron, -.11)
            block((1.14, y, 5.52), (10.9, .58, .54), iron)
            block((1.14, y-.32, 5.54), (10.3, .08, .042), jade)
        y, z = 2.66, 2.55
        for radius in (2.56, 2.17, 1.80):
            ring((focus, y, z), radius, .146, iron, count=12)
            ring((focus, y-.18, z), radius, .039, jade if radius != 2.17 else lava, count=12)
        for i in range(12):
            a = i * pi / 6
            x, zz = focus+2.52*cos(a), z+2.52*sin(a)
            block((x, y-.17, zz), (.38, .65, .36), copper, pi/4-a)
            if i % 2 == 0:
                rod((x, y, zz), (focus+3.57*cos(a), y+1.2, z+3.57*sin(a)), .097, iron)
        for side in (-1, 1):
            x = focus+side*2.68
            block((x, y, .64), (.69, 1.25, 3.37), iron, side*.18)
            line([(x+side*.18,y-.69,-1.1),(x,y-.69,1.81),(x-side*.9,y-.69,3.03)], .060, lava)
        for i in range(23):
            x, zz = rng.uniform(focus-1.4, focus+1.4), rng.uniform(z-1.45, z+1.45)
            if (x-focus)**2+(zz-z)**2 < 2.24:
                d = rng.uniform(.029, .195)
                rock((x, y+rng.uniform(-1.3,.37), zz), (d*.62, d, d*1.7), jade if i%3 else bone,
                     (0, rng.uniform(-.34,.34), i))
        crack = [(focus+.36*sin(i*2.37), y-.35 + .04*i, z-1.49+i*.2) for i in range(16)]
        line(crack, .031, jade)
        for side in (-1, 1):
            points = [(focus+side*.81,1.25,-1.002),(focus+side*1.14,.19,-1.002),
                      (focus+side*1.05,-1.28,-1.002),(focus+side*1.36,-4.7,-1.002)]
            line(points, .054, jade)
        x, y = (1.64,-1.79)
        rock((x,y,.347),(.19,.17,.22),iron,(0,-.2,0),2)
        plate([(x-.28,.15),(x+.23,.14),(x+.33,-.49),(x+.07,-.67),(x-.27,-.57)],y-.24,.38,shale)
        block((x,y-.26,-.16),(.32,.20,.39),copper, .13,.06)
        line([(x-.10,y-.388,-.33),(x-.11,y-.385,.03),(x+.065,y-.385,.03)],.019,jade)
        for dx in (-.11,.12):
            rod((x+dx,y,-.46),(x+dx*1.65,y-.08,-.96),.068,iron,7)
        rod((x+.20,y,.05),(x+.43,y+.07,-.26),.068,iron,7)
        rod((x+.43,y+.07,-.26),(x+.52,y+.11,-.13),.060,copper,7)
        rod((x+.52,y+.11,-.13),(x+.55,y+.12,-.37),.060,lava,8)
    render(OUT / ('tracks.png' if board else 'shaft.png'), 1140 if board else 1500, 820 if board else 900)


def portrait(kind):
    iron, copper, bone, jade, lava, shale = setup(True)
    accent = (lava, lava, jade, jade, lava, jade)[kind]
    camera((3.55, -8.2, 3.28), (0, 0, .67), 3.92 if kind == 0 else 4.28)
    area((-4, -3, 5), (0,0,.8), 570, (1,.79,.52), 3.4)
    area((1.2, 2.5, 2.8), (0,0,.8), 670, (.18,1,.79), 2.6)
    area((2, -4, 1.2), (0,0,.7), 190, (.83,.9,1), 3)
    if kind == 0:
        rock((0,.13,.77), (.59,.99,.43), iron, (0,-.16,0), 2)
        block((0,-.79,.91), (.66,.82,.39), copper, -.08, .10)
        block((0,-1.23,.82), (.46,.24,.21), iron)
        for x in (-.41,.41):
            block((x*.65,-1.208,1.012), (.19,.06,.08), accent)
            for y in (-.48,.66):
                knee = (x*1.63,y+(.24 if y < 0 else -.24),.43)
                foot = (x*1.88,y-.21,-.24)
                rod((x,y,.72),knee,.096,copper)
                rod(knee,foot,.08,iron)
                rod(foot,(foot[0],foot[1]-.22,foot[2]-.033),.074,bone,5,.015)
        for y in (-.19,.13,.46,.78):
            rock((0,y,1.15),(.34,.23,.25),bone,(0,.13,0))
        rod((0,.94,.72),(.13,1.47,1.06),.065,copper,7,.027)
    else:
        if kind == 3:
            rod((0,0,-.38),(0,0,1.47),.79,shale,9,.24)
        else:
            for x in (-.42,.42):
                rod((x*.78,0,.79),(x,-.10,.15),.198,iron,7,.15)
                block((x,-.16,-.17), (.36,.48,.64), copper if kind==4 else iron, .10*x, .076)
                block((x,-.25,-.47), (.39,.66,.19), iron)
        chest = (1.06,1.34,1.14, .85,1.15,1.59)[kind]
        rock((0,0,.94), (chest*.65,.49,.66), iron, (0,0,.18), 2)
        block((0,-.35,1.05), (chest,.32,.67), copper, .11, .14)
        block((0,-.52,.93), (chest*.5,.07,.16), accent)
        for x in (-1,1):
            rock((x*chest*.56,0,1.29), (.29,.34,.24), bone if kind in (2,5) else copper, (0,x*.35,0), 2)
            rod((x*chest*.56,0,1.23),(x*chest*.60,-.11,.74),.13,iron,8)
            rod((x*chest*.60,-.11,.74),(x*chest*.68,-.35,.49),.17,copper,8)
        if kind in (2,3,5):
            rock((0,0,1.73), (.46,.38,.48), iron, (0,0,0), 2)
            plate([(-.34,1.94),(0,2.14),(.37,1.91),(.26,1.54),(0,1.37),(-.27,1.54)], -.38, .15, bone)
            line([(-.20,-.429,1.82),(.05,-.448,1.73),(.24,-.426,1.81)], .026, accent)
        else:
            block((0,-.02,1.63), (.68,.68,.53), iron, -.17, .14)
            block((0,-.39,1.69), (.57,.13,.27), copper, -.17)
            block((0,-.465,1.72), (.39,.056,.087), accent, -.17)
        if kind == 1:
            rod((.53,.19,1.09),(.72,-1.14,.78),.29,copper,8,.19)
            rod((.72,-1.12,.78),(.74,-1.22,.755),.14,lava,8)
            for x in (-.36,.10):
                rod((x,.30,.29),(x,.30,1.34),.14,iron,8)
        elif kind == 2:
            outline = [(-.97,1.50),(-.28,1.64),(.08,1.42),(-.03,.41),(-.47,-.04),(-.92,.47)]
            plate(outline,-.65,.22,bone,.062)
            line([(-.44,-.71,.13),(-.45,-.71,1.48)],.047,jade)
        elif kind == 3:
            ring((0,.17,1.77),.61,.036,jade,count=9)
            rod((.79,-.42,-.45),(.71,-.43,2.18),.065,copper)
            rock((.71,-.43,2.25),(.12,.11,.24),jade,(0,-.3,0),2)
        elif kind == 4:
            for side in (-1,1):
                for spread in (-1,1):
                    x = side*.81
                    line([(x,-.27,.59), (x+.23*spread,-.63,.43), (x+.17*spread,-.82,.26)], .12,bone)
        else:
            for x in (-.86,.86):
                z = 1.34 + .1*x
                rock((x,.11,z),(.37,.44,.4),iron,(0,-.4*x,0),2)
                line([(x,.03,z+.34),(x*1.32,.09,z+.9),(x*.79,.24,z+1.12)],.057,copper)
                rod((x,-.3,.69),(x*1.32,-.72,.03),.19,bone,6,.12)
            ring((0,.18,1.85),.65,.044,jade,start=.17,arc=2.75,count=24)
    render(OUT / f'foe-{kind}.png', 370, 370)


def tool_card(name):
    iron, copper, bone, jade, lava, shale = setup()
    camera((2.9, -8.0, 3.35), (0, 0, .62), 5.15)
    area((-2.5, -4, 4), (0, 0, .4), 780, (1, .76, .52), 3.5)
    area((2.5, 1.5, 3), (0, 0, .7), 880, (.21, 1, .82), 3)
    area((2, -3, .3), (0, 0, .5), 160, (.50, .73, 1), 2)
    block((0, 1, -1.02), (90, 90, .32), shale)
    for x in (-2.10, 2.10):
        block((x, .29, -.81), (.075, 7, .10), copper)
    for y in (-1.75, -.95, -.15, .65, 1.45):
        block((0, y, -.86), (5, .71, .11), iron)
    rng = Random(28)
    for _ in range(22):
        x, y = rng.uniform(-2.3, 2.3), rng.uniform(-1.4, 1.5)
        size = rng.uniform(.03, .16)
        rock((x, y, -.71), (size, size * .67, size * .65), shale, (y, x, x*y))
    if name == 'hammer':
        # Offset the steel head around the neck so the face and piston read separately.
        handle_end = (-1.17, -.16, -.74)
        grip_end = (-.64, -.09, .05)
        neck = (.24, .04, 1.33)
        rod(handle_end, neck, .118, iron, 10)
        rod(handle_end, grip_end, .155, shale, 10)
        v = tuple((end - start) for start, end in zip(handle_end, grip_end))
        for index in range(1, 9):
            center = tuple(start + span * index / 10 for start, span in zip(handle_end, v))
            rod(center, tuple(a + b*.025 for a, b in zip(center, v)), .162, copper, 12)
        rod((-.04, .002, .92), neck, .239, copper, 10)
        block((.28, .03, 1.36), (1.65, .55, .62), iron, .50, .10)
        block((.13, -.29, 1.38), (.84, .16, .35), copper, .50, .065)
        rod((-.21, -.39, 1.57), (.46, -.39, 1.205), .067, jade, 8)
        block((.97, .03, .99), (.54, .83, .94), iron, .50, .10)
        block((1.19, .03, .87), (.13, .91, .91), bone, .50, .045)
        block((-.55, .03, 1.82), (.33, .68, .68), copper, .50, .08)
        for x, z in ((.77, 1.20), (.97, .79), (-.53, 1.86), (-.38, 1.62)):
            rod((x, -.32, z), (x, -.46, z), .073, iron, 6)
        for x, z in ((1.48, .41), (1.66, .58), (1.74, .79), (1.51, 1.03)):
            rod((x, -.05, z), (x+.14, -.07, z-.09), .019, lava, 6, .007)
    elif name == 'scribe':
        block((.06, .27, -.10), (2.60, .39, 1.78), iron, .09, .15)
        for radius in (.68, .82, 1.01):
            ring((.39, -.09, -.01), radius, .029, copper, count=8)
        ring((.39, -.17, -.01), .82, .035, jade, start=.26, arc=5.3, count=34)
        for theta in (.47, 1.91, 3.46, 5.1):
            x, z = .39 + 1.04*cos(theta), -.01 + 1.04*sin(theta)
            rod((x, .16, z), (x, -.25, z), .128, bone, 6, .07)
        rod((-1.45, -.51, 1.43), (-.24, -.48, .22), .165, iron, 8)
        rod((-1.02, -.51, 1.00), (-.51, -.49, .50), .19, copper, 8)
        rod((-.31, -.49, .32), (-.075, -.47, .06), .102, jade, 6, .014)
        line([(-.075,-.47,.06),(.12,-.38,-.01),(.17,-.27,.12),(.30,-.15,.08)], .025, jade)
    else:
        block((0, .22, 1.40), (3.36, .63, .37), iron, 0, .06)
        for x in (-1.34, 1.34):
            block((x, .23, .27), (.37, .64, 2.5), iron, 0, .07)
            block((x, -.14, .83), (.10, .11, .88), copper)
            rod((x, .26, 1.39), (x, .26, -.45), .11, bone, 10)
        for x in (-.76, 0, .76):
            rod((x, .19, 1.39), (x, -.025, .28), .20, copper, 8)
            rod((x, -.025, .51), (x, -.18, -.23), .115, iron, 8)
            block((x, -.24, -.12), (.62, .77, .45), iron, .12, .082)
            block((x, -.65, -.12), (.51, .10, .27), bone, .12, .025)
            block((x, -.69, -.11), (.32, .03, .054), jade, .12)
    render(OUT / f'card-{name}.png', 660, 440)


if '--cards-only' not in sys.argv:
    shaft()
    shaft(board=True)
    for index in range(6):
        portrait(index)
for name in ('hammer', 'scribe', 'ram'):
    tool_card(name)
