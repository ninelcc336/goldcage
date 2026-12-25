"""Small silent render to verify container -> Windows Blender -> shared output.

Run on the Windows host with:
  hostrun blender --background --python blender-hostrun-demo.py -- --gpu
Outputs are relative to this script, never hard-coded to a Linux or Windows drive.
"""
import argparse
import json
from pathlib import Path
import sys

import bpy
from mathutils import Vector

parser = argparse.ArgumentParser()
parser.add_argument('--gpu', action='store_true', help='Require NVIDIA OptiX for this verification')
parser.add_argument('--frames', type=int, default=8)
args = parser.parse_args(sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else [])
if not 1 <= args.frames <= 120:
    parser.error('--frames must be between 1 and 120')
output = Path(__file__).resolve().parent / 'output'
output.mkdir(exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.engine = 'CYCLES'
scene.cycles.samples = 8
devices = []
if args.gpu:
    prefs = bpy.context.preferences.addons['cycles'].preferences
    prefs.compute_device_type = 'OPTIX'
    prefs.get_devices()
    for device in prefs.devices:
        device.use = device.type == 'OPTIX'
        if device.use:
            devices.append(device.name)
    if not devices:
        raise RuntimeError('No NVIDIA OptiX device available to this Windows Blender process')
    scene.cycles.device = 'GPU'
scene.render.resolution_x = 320
scene.render.resolution_y = 180
scene.render.resolution_percentage = 100
scene.render.fps = 8
scene.frame_start = 1
scene.frame_end = args.frames
scene.render.image_settings.file_format = 'PNG'
scene.render.filepath = str(output / 'frame_')

bpy.ops.mesh.primitive_cube_add(location=(0, 0, 0.8), scale=(0.7, 0.7, 0.7))
cube = bpy.context.object
cube.rotation_euler.z = 0
cube.keyframe_insert(data_path='rotation_euler', frame=1)
cube.rotation_euler.z = 1.2
cube.keyframe_insert(data_path='rotation_euler', frame=args.frames)
material = bpy.data.materials.new('Blue')
material.diffuse_color = (0.05, 0.3, 0.75, 1)
cube.data.materials.append(material)
bpy.ops.mesh.primitive_plane_add(size=200)
bpy.ops.object.light_add(type='AREA', location=(2, -3, 5))
bpy.context.object.data.energy = 500
bpy.context.object.data.shape = 'DISK'
bpy.context.object.data.size = 4
bpy.ops.object.camera_add(location=(4, -6, 3.5))
camera = bpy.context.object
camera.rotation_euler = (Vector((0, 0, 0.7)) - camera.location).to_track_quat('-Z', 'Y').to_euler()
scene.camera = camera
bpy.ops.wm.save_as_mainfile(filepath=str(output / 'scene.blend'))
bpy.ops.render.render(animation=True)
report = {'platform': sys.platform, 'blender': bpy.app.version_string,
          'device': scene.cycles.device, 'gpu_devices': devices, 'frames': args.frames}
(output / 'report.json').write_text(json.dumps(report, indent=2), encoding='utf-8')
print(json.dumps(report))
