"""Render the expedition's original scenes with Blender 4.5 in background mode.

Run `blender -b -t 8 --python tool/expedition_art.py -- path/to/render-dir`.
The output is PNG. The Flutter assets use the corresponding WebP exports.
"""

from math import cos, pi, sin
from pathlib import Path
from random import Random
import sys

import bpy
from mathutils import Vector


OUT = Path(sys.argv[sys.argv.index('--') + 1])
OUT.mkdir(parents=True, exist_ok=True)
SELECTION = sys.argv[sys.argv.index('--') + 2:]
TAU = 2 * pi


def surface(name, color, metal=0, emission=0, relief=.16):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*color, 1)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    shader = nodes.get('Principled BSDF')
    shader.inputs['Metallic'].default_value = metal
    shader.inputs['Roughness'].default_value = .34 if metal else .62
    shader.inputs['Emission Color'].default_value = (*color, 1)
    shader.inputs['Emission Strength'].default_value = emission
    noise = nodes.new('ShaderNodeTexNoise')
    noise.inputs['Scale'].default_value = 12
    noise.inputs['Detail'].default_value = 4
    ramp = nodes.new('ShaderNodeValToRGB')
    ramp.color_ramp.elements[0].position = .23
    ramp.color_ramp.elements[0].color = (*(c * .24 for c in color), 1)
    ramp.color_ramp.elements[1].position = .83
    ramp.color_ramp.elements[1].color = (*(min(c * 1.6, 1) for c in color), 1)
    links.new(noise.outputs['Fac'], ramp.inputs[0])
    links.new(ramp.outputs[0], shader.inputs['Base Color'])
    bump = nodes.new('ShaderNodeBump')
    bump.inputs['Strength'].default_value = relief
    bump.inputs['Distance'].default_value = .09
    links.new(noise.outputs['Fac'], bump.inputs['Height'])
    links.new(bump.outputs[0], shader.inputs['Normal'])
    return mat


def finish(obj, mat, bevel=0):
    obj.data.materials.append(mat)
    if bevel:
        modifier = obj.modifiers.new('Worn edges', 'BEVEL')
        modifier.width = bevel
        modifier.segments = 2
        obj.modifiers.new('Face normals', 'WEIGHTED_NORMAL')
    return obj


def block(pos, size, mat, spin=0, bevel=.04):
    bpy.ops.mesh.primitive_cube_add(size=1, location=pos)
    obj = bpy.context.object
    obj.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.rotation_euler[1] = spin
    return finish(obj, mat, bevel)


def rock(pos, scale, mat, rotation=(0, 0, 0), detail=1):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=detail, radius=1, location=pos)
    obj = bpy.context.object
    obj.scale = scale
    obj.rotation_euler = rotation
    return finish(obj, mat)


def rod(start, end, radius, mat, sides=12, tip=None):
    vector = Vector(end) - Vector(start)
    bpy.ops.mesh.primitive_cone_add(
        vertices=sides, radius1=radius, radius2=radius if tip is None else tip,
        depth=vector.length, location=(Vector(start) + Vector(end)) / 2,
    )
    obj = bpy.context.object
    obj.rotation_euler = vector.to_track_quat('Z', 'Y').to_euler()
    return finish(obj, mat, min(radius * .12, .04))


def line(coords, width, mat, loop=False):
    curve = bpy.data.curves.new('Inlay', 'CURVE')
    curve.dimensions = '3D'
    curve.bevel_depth = width
    curve.bevel_resolution = 2
    spline = curve.splines.new('POLY')
    spline.points.add(len(coords) - 1)
    for point, (x, y, z) in zip(spline.points, coords):
        point.co = (x, y, z, 1)
    spline.use_cyclic_u = loop
    obj = bpy.data.objects.new('Inlay', curve)
    bpy.context.collection.objects.link(obj)
    return finish(obj, mat)


def ring(pos, radius, width, mat, axis='vertical', start=0, arc=TAU, count=56):
    x, y, z = pos
    points = []
    for i in range(count + 1):
        a = start + arc * i / count
        t, s = radius * cos(a), radius * sin(a)
        points.append((x + t, y, z + s) if axis == 'vertical' else (x + t, y + s, z))
    return line(points, width, mat)


def plate(outline, y, depth, mat, bevel=.035):
    vertices = [(x, front, z) for front in (y, y + depth) for x, z in outline]
    n = len(outline)
    faces = [list(reversed(range(n))), list(range(n, 2 * n))]
    faces.extend((i, (i + 1) % n, (i + 1) % n + n, i + n) for i in range(n))
    mesh = bpy.data.meshes.new('Relief')
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    obj = bpy.data.objects.new('Relief', mesh)
    bpy.context.collection.objects.link(obj)
    return finish(obj, mat, bevel)


def look(obj, point):
    obj.rotation_euler = (Vector(point) - obj.location).to_track_quat('-Z', 'Y').to_euler()


def area(pos, point, energy, color, size):
    bpy.ops.object.light_add(type='AREA', location=pos)
    lamp = bpy.context.object
    look(lamp, point)
    lamp.data.energy = energy
    lamp.data.color = color
    lamp.data.shape = 'DISK'
    lamp.data.size = size


def camera(pos, point, width):
    bpy.ops.object.camera_add(location=pos)
    obj = bpy.context.object
    look(obj, point)
    obj.data.type = 'ORTHO'
    obj.data.ortho_scale = width
    bpy.context.scene.camera = obj


def scene(accent, rng, bloom=False):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 12
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 4
    scene.render.image_settings.file_format = 'PNG'
    scene.view_settings.view_transform = 'AgX'
    if bloom:
        scene.use_nodes = True
        nodes = scene.node_tree.nodes
        glare = nodes.new('CompositorNodeGlare')
        glare.glare_type = 'FOG_GLOW'
        glare.inputs['Threshold'].default_value = 1.9
        glare.inputs['Strength'].default_value = .44
        scene.node_tree.links.new(nodes.get('Render Layers').outputs['Image'], glare.inputs[0])
        scene.node_tree.links.new(glare.outputs['Image'], nodes.get('Composite').inputs[0])
    scene.world = bpy.data.worlds.new('Night')
    scene.world.use_nodes = True
    scene.world.node_tree.nodes['Background'].inputs[0].default_value = (.12, .14, .24, 1)
    scene.world.node_tree.nodes['Background'].inputs[1].default_value = .29
    stone = surface('Split basalt', (.075, .067, .105))
    bronze = surface('Weathered gold', (.64, .26, .072), .72)
    ceramic = surface('Glazed mineral', accent, .22)
    pearl = surface('Bone / oxidized silver', (.53, .68, .63), .42)
    luminous = surface('Energy', accent, .12, 4, .04)
    block((0, 0, -1.96), (200, 200, .6), stone)
    area((-3, -4, 5), (0, 0, 0), 480, (1, .78, .56), 3)
    area((2, 3, 2.5), (0, 0, .2), 660, tuple(.40 + .60 * c for c in accent), 3)
    area((3, -2, 1), (0, 0, 0), 155, (.45, .59, 1), 3)
    for _ in range(30):
        x, y = rng.uniform(-8, 8), rng.uniform(-1, 11)
        d = rng.uniform(.09, .58)
        rock((x, y, -1.65), (d * 1.4, d, d), stone, (rng.random(), rng.random(), rng.random()))
    return stone, bronze, ceramic, pearl, luminous


def plinth(stone, bronze, size=1.45):
    rod((0, .22, -1.68), (0, .22, -1.31), size, stone, 8, size * .91)
    ring((0, .22, -1.34), size * .94, .023, bronze, 'horizontal', count=8)


def particles(rng, mat, count=20, x=0):
    for _ in range(count):
        scale = rng.uniform(.011, .033)
        p = (x + rng.uniform(-2, 2), rng.uniform(-.7, 1.4), rng.uniform(-.9, 1.8))
        rock(p, (scale, scale, scale * rng.uniform(1, 3)), mat, (0, rng.random(), 0))


def card_setting(index, rng, stone, gold, color, light):
    if index in (0, 2, 9, 11):
        for i, x in enumerate((-2.65, -1.95, 1.96, 2.58)):
            height = rng.uniform(1.2, 2.9)
            rock((x, 1.77 + i * .46, height - 1.73), (.60, .86, height),
                 stone, (0, rng.uniform(-.34, .34), rng.random()), 2)
        line([(-2.6, -.02, -1.64), (-.88, -.72, -1.65), (.18, -.77, -1.65),
              (.88, -.97, -1.64), (2.3, -1.77, -1.65)], .024, light)
    elif index in (3, 8, 12, 17):
        for i in range(9):
            x = rng.choice((-1, 1)) * rng.uniform(1.6, 3.8)
            y = rng.uniform(.30, 4.4)
            rock((x, y, -1.29), (.56, .73, .50), stone, (0, rng.random(), 0), 2)
            rock((x, y, -.89), (.45, .57, .22), color, (0, rng.random(), 0), 2)
        for x in (-2.2, 1.9):
            rock((x, 3.22, 1.8), (1.02, .83, 3.42), stone, (0, x * -.13, .3), 2)
    elif index in (4, 6, 7, 10, 13, 16):
        for x in (-2.1, 2.1):
            block((x, 2.7, .27), (.50, .62, 4.10), stone, .075 * x)
            for z in (-1.51, .88, 2.15):
                block((x, 2.65, z), (.78, .94, .15), gold)
        ring((0, 2.73, 1.18), 2.10, .14, stone, start=0, arc=pi)
        ring((0, 2.35, 1.18), 2.16, .036, gold, start=0, arc=pi)
        block((0, 3.08, -1.4), (8, 2.7, .47), stone)
    else:
        rod((0, .38, -1.64), (0, .38, -1.60), 2.4, color, 12)
        ring((0, .38, -1.586), 2.32, .029, gold, 'horizontal', count=12)
        for a in (.30, 1.18, 2.4, 3.4):
            x, y = 2.8 * cos(a), 3.1 + 1.9 * sin(a)
            rod((x, y, -1.65), (x, y, .01), .46, stone, 6, .28)
            rock((x, y, .22), (.27, .23, .54), color, (0, a * .14, 0))


def card(index):
    accents = [(.9,.15,.07), (.06,.62,.56), (1,.28,.065), (.07,.62,.36),
               (.35,.31,.94), (.12,.70,.82), (.62,.18,.89), (.4,.24,.78),
               (.58,.88,.1), (1,.32,.04), (.86,.49,.18), (.88,.13,.24),
               (.07,.56,.32), (.08,.60,.84), (1,.48,.08), (.40,.09,.8),
               (.62,.33,.89), (.49,.74,.13)]
    rng = Random(405 + index)
    stone, gold, color, pale, light = scene(accents[index], rng)
    camera((2.7, -8, 3.4), (0, 0, .25), 4.45)
    card_setting(index, rng, stone, gold, color, light)
    particles(rng, light)

    if index == 0:
        bow = [(-.8 + 1.05 * cos(-1.52 + i * 3.04 / 44), 0, 1.51 * sin(-1.52 + i * 3.04 / 44)) for i in range(45)]
        line(bow, .10, gold)
        line([(x + .13, .025, z) for x, _, z in bow[3:-3]], .053, pale)
        line([bow[0], (-.70, -.08, -.12), (-.25, -.20, .06)], .019, light)
        line([bow[-1], (-.72, -.1, .38), (-1.12, -.18, .33)], .019, light)
        rod((.18, 0, -.32), (.22, 0, .32), .16, stone)
    elif index == 1:
        plate([(-.94,-.66),(.92,-.66),(.18,1.46)], -.46, .74, color, .075)
        plate([(-.68,-.50),(.62,-.50),(.14,1.01)], -.485, .01, pale)
        line([(-2.4,.32,1.07),(-.25,-.47,.12)], .039, pale)
        for i, material in enumerate((light, gold, pale)):
            line([(.21,-.50,.07),(2.5,-.4,.78 - i * .53)], .023, material)
        plinth(stone, gold)
    elif index == 2:
        bottom, top = (-.66, -.05, -1.40), (.48, .04, .91)
        rod(bottom, top, .125, gold)
        rod(bottom, (-.29, -.018, -.65), .172, stone)
        for i in range(8):
            f = i / 27
            a = tuple(k + (v - k) * f for k, v in zip(bottom, top))
            b = tuple(k + (v - k) * (f + .012) for k, v in zip(bottom, top))
            rod(a, b, .181, gold, 12)
        block((.45, .02, .95), (2.02, .92, .80), stone, .36, .135)
        for x, z in ((-.46,1.30),(1.35,.64)):
            block((x, .02, z), (.24, 1.01, .87), gold, .36, .055)
        plate([(-.35,.90),(.30,1.16),(.54,.97),(.85,.95),(1.16,.62),(.40,.72),(.08,.61)], -.452, .025, color)
        line([(-.42,-.5,1.17),(.15,-.5,1.00),(.11,-.5,.85),(.85,-.5,.71),(1.10,-.5,.53)], .025, light)
        for i in range(10):
            rock((rng.uniform(-1.7,1.8),rng.uniform(-.5,1.2),rng.uniform(-1.45,-.7)),
                 (.24,.17,.11), stone, (0,rng.random(),0))
    elif index == 3:
        for x, y, z in ((-.75,.52,.14),(.64,.45,.26),(-.04,-.55,0)):
            outline = [(x+a,z+b) for a,b in ((-.62,.64),(0,.94),(.62,.64),(.53,-.3),(0,-1.01),(-.53,-.3))]
            plate(outline, y, .16, gold)
            plate([(x+(a-x)*.85,z+(b-z)*.85) for a,b in outline], y-.07, .10, color)
            rock((x,y-.18,z+.17), (.23,.14,.32), pale, detail=2)
            line([(x,y-.075,z+.72),(x+.31,y-.075,z+.39),(x,y-.075,z-.59),(x-.31,y-.075,z+.39)], .025, light, True)
    elif index == 4:
        for x in (-1.14,1.14):
            block((x,.36,.16), (.36,.58,3.16), stone, .02, .04)
        ring((0,.36,.65),1.13,.115,gold,start=.02,arc=pi)
        ring((0,-.07,.65),.94,.032,light,start=.02,arc=pi)
        rod((0,.03,1.64),(.43,-.29,-.63),.047,gold)
        rod((.43,-.48,-.63),(.43,.06,-.63),.43,gold,48)
        rod((.43,-.52,-.63),(.43,-.46,-.63),.33,color,40)
        ring((.43,-.55,-.63),.23,.016,light)
    elif index == 5:
        ring((0,.08,.43),1.00,.11,gold)
        ring((0,-.04,.43),.88,.035,pale)
        rod((0,.04,-1.45),(0,.08,-.54),.12,gold)
        for i in range(8):
            a, b = i * TAU / 8, (i+1) * TAU / 8
            inset = (sin(i*31)*.13,cos(i*24)*.17+.43)
            plate([inset,(.85*cos(a),.43+.85*sin(a)),(.86*cos(b),.43+.86*sin(b))], -.025-i*.019,.055,pale if i%3 else color,.008)
        line([(-.75,-.20,1.00),(-.19,-.20,.53),(.11,-.20,.44),(.38,-.20,.12),(.78,-.20,-.11)],.025,light)
    elif index in (6, 7):
        positions = [(-1.06,.08,-.45),(1.08,.25,.43)] if index == 6 else [(0,.18,0)]
        for x,y,z in positions:
            for offset, radius in ((-.24,.63),(-.12,.51),(.17,.59)):
                rod((x,y+offset-.10,z),(x,y+offset+.09,z),radius,gold,24)
            rod((x,y-.42,z),(x,y+.42,z),.25,stone,12)
            for j in range(12):
                a = j * TAU / 12
                block((x+.61*cos(a),y-.23,z+.61*sin(a)),(.11,.13,.11),pale, a, .008)
            ring((x,y-.442,z),.36,.028,light)
        for j in range(3):
            line([(-1.8 + k*.052, -.28 - .13*sin(k*.12+j), .5*sin(k*.10+j*.25) + j*.1) for k in range(69)], .017, light)
        if index == 7:
            rod((0, .13, 0), (.97, -.17, 1.28), .10, pale)
            rock((.99,-.21,1.28),(.24,.18,.20), color, detail=2)
    elif index == 8:
        plinth(stone,gold,1.7)
        for x,y,z,r in ((-.74,.25,-.03,.63),(.25,.04,.89,.82),(.93,.21,-.39,.43),(-.3,-.57,-.62,.31)):
            rod((x+.1,y,-1.35),(x,y,z),.10,pale,16,.05)
            rock((x,y,z), (r,r,.24+r*.22), color, detail=3)
            ring((x,y,z-.08),r*.84,.028,light,'horizontal')
            for j in range(12):
                a=j*TAU/12
                line([(x,y,z-.15),(x+r*.80*cos(a),y+r*.80*sin(a),z-.04)],.015,light)
    elif index == 9:
        rod((0,.64,.63),(0,.91,.63),1.08,stone,70)
        for radius,width,mat in ((1.064,.034,gold),(1.10,.062,light),(1.23,.022,color)):
            ring((0,.62,.63),radius,width,mat,start=.29,arc=4.96)
        for x in (-1.4,-.44,.55,1.44):
            rock((x,.3,-1.28),(1,.83,.79+rng.random()*.6),stone,(.4,0,rng.random()))
        line([(-1.7,-.18,-.48),(-.8,-.30,-.03),(.33,-.31,.29),(1.73,-.25,1.23)],.031,light)
    elif index in (10,11):
        if index == 10:
            for x,y,z in ((-.91,.02,-.16),(.74,.41,.52)):
                plate([(x-1,y+z+.49),(x+.04,z-.15),(x+.83,z+.68),(x+.57,z-.39),(x+.15,z-.61)],y,.035,pale,.015)
                plate([(x+.04,z-.15),(x+.83,z+.68),(x+.29,z-.41),(x+.15,z-.61)],y-.08,.03,gold,.012)
                line([(x-.85,y-.08,z+.45),(x+.04,y-.12,z-.15),(x+.29,y-.13,z-.41)],.018,light)
        else:
            for direction, y, z in ((-1,-.14,.14),(1,.18,-.03)):
                outline = [(.23*direction,z+.92),(1.24*direction,z+1.14),(1.01*direction,z-.99),(.03*direction,z-.79),(.29*direction,z-.35),(.06*direction,z-.09),(.42*direction,z+.17),(.19*direction,z+.42)]
                plate(outline,y,.035,pale,.014)
                for i in range(7):
                    line([(.49*direction,y-.021,z+.58-i*.17),((.79+rng.random()*.19)*direction,y-.021,z+.62-i*.17)],.016,gold)
            line([(-1,-.36,-.68),(-.24,-.33,-.21),(.23,-.36,.26),(.82,-.28,.77)],.028,light)
    elif index == 12:
        rock((0,0,-.09),(1.33,.74,1.42),gold,detail=2)
        rock((0,-.18,.06),(1.24,.75,1.35),color,(0,.23,0),2)
        ring((0,-.66,.11),.74,.032,pale,count=6)
        for j in range(6):
            a = j * TAU / 6
            line([(.74*cos(a),-.66,.11+.74*sin(a)),(1.07*cos(a),-.44,.11+1.07*sin(a))],.028,gold)
        rock((0,-.89,.11),(.32,.11,.34),color,detail=2)
    elif index == 13:
        block((0,.01,1.52),(2.58,.44,.28),stone,-.07)
        for x,z in ((-.85,-.76),(0,-.27),(.82,.14)):
            rod((x,.04,1.38),(x,.04,z+.45),.018,gold)
            rock((x,.04,z),(.31,.29,.56),color,detail=2)
            ring((x,.04,z),.31,.04,gold,'horizontal',count=12)
            rock((x,-.29,z),(.13,.042,.24),light)
    elif index == 14:
        plinth(stone,gold)
        rock((0,.12,.06),(.74,.61,1.08),color,detail=1)
        rock((0,-.32,.03),(.49,.27,.62),light,detail=1)
        for j in range(6):
            a = j * TAU / 6
            line([(0,.10,1.14),(.73*cos(a),.1+.60*sin(a),.11),(0,.10,-1.03)],.055,gold)
        ring((0,.1,1.24),.25,.056,gold)
        ring((0,.10,-.38),.67,.042,gold,'horizontal',count=6)
    elif index == 15:
        camera((2, -5, 7), (0, 0, -.17), 4.12)
        rod((0,0,-1.25),(0,0,-.72),.83,stone,36,1.36)
        rod((0,0,-.71),(0,0,-.68),1.30,color,40)
        ring((0,0,-.65),1.36,.08,gold,'horizontal')
        for q in range(2):
            spiral = []
            for i in range(140):
                t=i/139
                a=4.2*pi*t+q*pi
                r=.07+1.15*t
                spiral.append((r*cos(a),r*sin(a),-.60+t*t*.58+sin(t*13)*.09))
            line(spiral,.031,light)
        rock((0,0,-.47),(.18,.18,.14),stone,detail=2)
    elif index == 16:
        for x in (-1.06,1.06):
            block((x,.20,0),(.27,.43,3.20),stone)
            block((x,-.04,.11),(.08,.045,2.58),gold)
        for z in (-1.18,.82,1.42):
            rod((-1.24,.15,z),(1.24,.15,z),.12,gold)
        for i in range(11):
            x=-.95+i*.19
            line([(x,.12,1.40),(x,-.21+.16*sin(i*.61),.28),(x,.09,-1.16)],.020,light if i%3 else pale)
        for z in (-.22,-.53,-.81):
            line([(-1.02,-.09,z),(-.45,-.23,z+.13),(.34,-.18,z-.12),(1.01,-.01,z+.16)],.055,color)
    else:
        plinth(stone,gold,1.52)
        for x,y,z in ((-.64,.22,-.09),(.77,.11,.28)):
            rock((x,y,z),(.58,.43,.82),stone,(0,x*.32,0),2)
            rock((x,y-.33,z+.03),(.44,.19,.59),color,(0,x*.32,0),2)
            rock((x,y-.51,z+.17),(.23,.091,.31),light,(0,x*.32,0),2)
            for i in range(3):
                line([(x,y-.44,z+.01),(x+i*.12-.10,y-.48,z+.54),(x+(i-1)*.25,y-.17,z+.96+i*.08)],.027,pale)
    render(OUT / f'{index:02d}.png', 448, 448)


def landscape(stage, hero=False):
    palettes = [(1,.36,.09),(.16,.61,1),(.9,.18,.12),(.69,.24,1)]
    accent = palettes[stage]
    rng = Random(967 + stage)
    stone, gold, color, pale, light = scene(accent, rng, bloom=True)
    x0 = 2.3 if hero else 0
    focus = (0, 1, 1.85 if hero else .95)
    camera((.3,-12,4.4), focus, 15.2 if hero else 16.4)
    for i in range(26):
        x = rng.uniform(-15, 15)
        y = rng.uniform(2.8, 12)
        height = rng.uniform(1.0, 5.2) * (.45 if abs(x-x0) < 2.2 else 1)
        rock((x,y,height-rng.uniform(1.0,2.9)),(rng.uniform(.63,1.6),rng.uniform(.65,1.65),height),stone,
             (.19*rng.random(),rng.uniform(-.33,.33),rng.random()))
    area((x0,1.4,6),(x0,1.6,0),1900,tuple(.40+.60*c for c in accent),5)
    if stage == 0:
        for x in (x0-3.1,x0+3.1):
            for j in range(4):
                block((x+sin(j)*.10,1.34,-1.32+j*.70),(1.05-j*.098,.92,.64),stone,.06*sin(j+.5),.08)
            rock((x,1.32,2.02),(.54,.49,.95),color,(0,-x*.075,0))
        for radius,start,arc in ((2.78,.16,2.65),(2.42,2.99,2.95),(1.94,-.60,4.02)):
            ring((x0,1.44,2.15),radius,.115,gold,start=start,arc=arc)
            ring((x0,1.34,2.15),radius-.15,.041,light,start=start+.08,arc=arc-.2)
            for i in range(9):
                a=start+arc*i/9
                rock((x0+radius*cos(a),1.44,2.15+radius*sin(a)),(.18,.21,.19),gold)
        rock((x0,1.29,2.03),(.79,.45,1.25),color,(0,.35,0))
        rock((x0,.93,2.18),(.26,.22,.72),light,(0,.35,0))
        line([(x0+.48,.76,2.9),(x0+.31,.70,2.36),(x0+.02,.77,2.26),(x0-.2,1.03,1.59)],.06,light)
    elif stage == 1:
        for radius,z in ((3.15,-.72),(2.68,-.12),(2.13,.41),(1.40,.89)):
            ring((0,1.51,z),radius,.19,stone,'horizontal',count=12)
            ring((0,1.51,z+.11),radius,.038,light,'horizontal',count=12)
        for i,x in enumerate((-4,-2.2,-.8,.8,2.2,4)):
            z = .60 + abs(x)*.38
            rod((x,1.77,z+.42),(x,1.77,5),.028,gold)
            rock((x,1.77,z),(.31,.28,.66),pale,(0,i*.28,0),2)
            rock((x,1.50,z),(.13,.098,.32),light)
    elif stage == 2:
        for sign in (-1,1):
            for j in range(5):
                x=sign*(5.37+j*.26)
                z=-1.26+j*.67
                block((x,1.15,z),(3.16-j*.37,1.13,.59),stone,-sign*.087,.09)
                block((x,.52,z), (2.84-j*.35,.20,.15),gold,-sign*.087,.035)
            rock((sign*4.25,.83,.76),(.57,.29,1.14),light,(0,-sign*.32,0))
        for i in range(13):
            x=-5+i*.77
            rock((x,2.19,.87+.44*cos(i)),(.44,.31,.47),stone,(0,i*.23,0))
    else:
        for x in (-3.9,3.9):
            block((x,1.64,.9),(.92,1.40,5.23),stone,-.06*x,.095)
            line([(x, .89,-1.23),(x,.89,2.42),(x*.60,1.21,3.81)],.067,gold)
        for z,r in ((-.51,2.98),(2.63,2.55)):
            rod((-r,1.31,z),(r,1.31,z),.21,gold,16)
        for i in range(18):
            x=-2.64+i*.31
            line([(x,1.38,2.61),(x*.54,.97,.80+.24*sin(i)),(x,1.24,-.47)],.024,light if i%3 else pale)
        rock((0,1.02,.75),(.59,.27,.92),color,(0,.35,0),2)
    for j in range(18):
        scale=rng.uniform(.08,.31)
        rock((x0+rng.uniform(-2.9,2.9),rng.uniform(.55,2.8),rng.uniform(-.4,5.1)),(scale,scale,scale*1.4),gold if j%5==0 else stone,(.5,rng.random(),0))
    for i in range(17):
        x=-8+i
        block((x,-1.13+.095*sin(i*1.5),-1.46),(.94,2,.30),stone,.025*cos(i),.06)
        if i%2 == 0:
            block((x,-1.84,-1.27),(.27,.04,.03),gold)
    line([(x0,1.4,-1.6),(x0-.4,.21,-1.58),(x0+.7,-.66,-1.23),(x0+1.2,-1.22,-1.34),(x0+.99,-2.22,-1.56),(x0+2.09,-4.3,-1.63)],.07,light)
    particles(rng,light,52,x0)
    render(OUT / ('citadel.png' if hero else f'arena-{stage}.png'), 1440 if hero else 1024, 940 if hero else 420)


def render(path, width, height):
    scene = bpy.context.scene
    scene.render.resolution_x = width
    scene.render.resolution_y = height
    scene.render.resolution_percentage = 100
    scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)


if __name__ == '__main__':
    if 'cards' not in SELECTION:
        landscape(0, hero=True)
        for stage in range(4):
            landscape(stage)
    if 'arenas' not in SELECTION:
        for index in range(18):
            card(index)
