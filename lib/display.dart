import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'descent/style.dart';

const _displayChannel = MethodChannel('riftborn/display');

Future<Map<String, Object?>> readDisplay() async {
  try {
    return await _displayChannel.invokeMapMethod<String, Object?>('read') ?? {};
  } on MissingPluginException {
    return {};
  } on PlatformException {
    return {};
  }
}

Future<void> showDisplayDetails(BuildContext context) async {
  final flutterHz = View.of(context).display.refreshRate;
  final info = await readDisplay();
  if (!context.mounted) return;
  final hz = (info['displayHz'] as num?)?.toDouble() ?? flutterHz;
  final compositor = info['compositorHz'] as num?;
  final app = info['applicationHz'] as num?;
  final requested = info['requestedHz'] as num?;
  final gpu = info['gpu'] as String?;
  final lines = [
    if (hz > 1) '窗口所在屏幕　${_rate(hz)}',
    if (compositor != null) 'Windows 合成节奏　${_rate(compositor)}',
    if (app != null) 'Android 应用刷新率　${_rate(app)}',
    if (requested != null) '向 Android 请求　${_rate(requested)}',
    if (gpu != null) '渲染显卡　$gpu',
  ];
  await showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('显示与渲染'),
      content: Text(lines.isEmpty ? '系统未提供当前屏幕的刷新率。' : lines.join('\n')),
      actions: [ShaftButton('关闭', onPressed: () => Navigator.pop(context))],
    ),
  );
}

String _rate(num hz) =>
    '${hz.toStringAsFixed(hz.roundToDouble() == hz ? 0 : 2)} Hz';
