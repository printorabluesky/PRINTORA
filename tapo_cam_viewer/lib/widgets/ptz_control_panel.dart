import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/camera_config.dart';
import '../services/onvif_ptz_service.dart';

class PtzControlPanel extends StatefulWidget {
  const PtzControlPanel({
    super.key,
    required this.camera,
    required this.onvifService,
  });

  final CameraConfig camera;
  final OnvifPtzService onvifService;

  @override
  State<PtzControlPanel> createState() => _PtzControlPanelState();
}

class _PtzControlPanelState extends State<PtzControlPanel> {
  double _speed = 0.6;
  bool _loadingPresets = false;
  bool _busyCommand = false;
  String? _statusMessage;
  bool _isError = false;
  List<CameraPreset> _presets = const [];

  @override
  void initState() {
    super.initState();
    _loadPresets();
  }

  Future<void> _loadPresets() async {
    setState(() {
      _loadingPresets = true;
      _statusMessage = null;
      _isError = false;
    });
    try {
      final list = await widget.onvifService.getPresets(widget.camera);
      if (!mounted) return;
      setState(() {
        _presets = list;
        _loadingPresets = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingPresets = false;
        _statusMessage = e.toString();
        _isError = true;
      });
    }
  }

  Future<void> _startMove(double dx, double dy) async {
    setState(() {
      _busyCommand = true;
      _statusMessage = null;
      _isError = false;
    });
    try {
      await widget.onvifService.continuousMove(
        widget.camera,
        pan: dx * _speed,
        tilt: dy * _speed,
      );
    } catch (e) {
      _showStatus(e.toString(), isError: true);
    }
  }

  Future<void> _stopMove() async {
    try {
      await widget.onvifService.stop(widget.camera);
    } catch (e) {
      _showStatus(e.toString(), isError: true);
    } finally {
      if (mounted) {
        setState(() => _busyCommand = false);
      }
    }
  }

  Future<void> _stepMove(double dx, double dy) async {
    if (_busyCommand) return;
    setState(() {
      _busyCommand = true;
      _statusMessage = null;
      _isError = false;
    });
    try {
      await widget.onvifService.stepMove(
        widget.camera,
        pan: dx * _speed,
        tilt: dy * _speed,
      );
    } catch (e) {
      _showStatus(e.toString(), isError: true);
    } finally {
      if (mounted) {
        setState(() => _busyCommand = false);
      }
    }
  }

  Future<void> _gotoPreset(CameraPreset preset) async {
    _showStatus('Moving to "${preset.name}"...');
    try {
      await widget.onvifService.gotoPreset(widget.camera, preset.token);
      _showStatus('Moved to "${preset.name}"');
    } catch (e) {
      _showStatus(e.toString(), isError: true);
    }
  }

  Future<void> _promptSavePreset() async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Save PTZ Preset'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Preset Name',
            hintText: 'e.g. Front Door, Desk, Gate',
          ),
          onSubmitted: (v) => Navigator.of(ctx).pop(v.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();

    if (name == null || name.isEmpty) return;

    _showStatus('Saving preset "$name"...');
    try {
      await widget.onvifService.setPreset(widget.camera, name);
      _showStatus('Saved "$name"');
      await _loadPresets();
    } catch (e) {
      _showStatus(e.toString(), isError: true);
    }
  }

  void _showStatus(String message, {bool isError = false}) {
    if (!mounted) return;
    setState(() {
      _statusMessage = message;
      _isError = isError;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFF101722),
      padding: const EdgeInsets.all(16),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.control_camera_rounded,
                  color: Color(0xFF00D4FF),
                  size: 20,
                ),
                const SizedBox(width: 8),
                const Text(
                  'PTZ Control',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                Text(
                  'ONVIF :${widget.camera.onvifPort}',
                  style: const TextStyle(fontSize: 11, color: Colors.white54),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _buildDirectionPad(),
            const SizedBox(height: 16),
            _buildSpeedSelector(),
            if (_statusMessage != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: (_isError ? Colors.redAccent : const Color(0xFF00D4FF))
                      .withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: _isError ? Colors.redAccent : const Color(0xFF00D4FF),
                    width: 1,
                  ),
                ),
                child: Text(
                  _statusMessage!,
                  style: TextStyle(
                    fontSize: 12,
                    color: _isError ? Colors.red[200] : Colors.white,
                  ),
                ),
              ),
            ],
            const Divider(height: 28, color: Colors.white12),
            Row(
              children: [
                const Text(
                  'Saved Presets',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Refresh Presets',
                  visualDensity: VisualDensity.compact,
                  onPressed: _loadingPresets ? null : _loadPresets,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                ),
                IconButton(
                  tooltip: 'Save Current Position',
                  visualDensity: VisualDensity.compact,
                  onPressed: _promptSavePreset,
                  icon: const Icon(
                    Icons.add_location_alt_rounded,
                    size: 18,
                    color: Color(0xFF00D4FF),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (_loadingPresets)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              )
            else if (_presets.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  'No presets found yet. Move the camera and click + to save a preset angle.',
                  style: TextStyle(fontSize: 12, color: Colors.white54),
                ),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _presets.map((preset) {
                  return OutlinedButton.icon(
                    onPressed: () => _gotoPreset(preset),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white24),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                    icon: const Icon(
                      Icons.place_rounded,
                      size: 16,
                      color: Color(0xFF00D4FF),
                    ),
                    label: Text(preset.name),
                  );
                }).toList(),
              ),
            const SizedBox(height: 16),
            const Text(
              'PC Tip: Hold arrows or press W/A/S/D to pan & tilt.\n'
              'TV Tip: Navigate with D-Pad and press OK to nudge camera.',
              style: TextStyle(fontSize: 11, color: Colors.white38, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDirectionPad() {
    return Center(
      child: SizedBox(
        width: 196,
        height: 196,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _PtzDirectionButton(
              icon: Icons.keyboard_arrow_up_rounded,
              tooltip: 'Tilt Up',
              onHoldStart: () => _startMove(0, 1),
              onHoldEnd: _stopMove,
              onStep: () => _stepMove(0, 1),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _PtzDirectionButton(
                  icon: Icons.keyboard_arrow_left_rounded,
                  tooltip: 'Pan Left',
                  onHoldStart: () => _startMove(-1, 0),
                  onHoldEnd: _stopMove,
                  onStep: () => _stepMove(-1, 0),
                ),
                SizedBox(
                  width: 56,
                  height: 56,
                  child: FilledButton(
                    onPressed: _stopMove,
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white10,
                      foregroundColor: Colors.white,
                      padding: EdgeInsets.zero,
                      shape: const CircleBorder(),
                    ),
                    child: const Icon(Icons.stop_rounded, size: 26),
                  ),
                ),
                _PtzDirectionButton(
                  icon: Icons.keyboard_arrow_right_rounded,
                  tooltip: 'Pan Right',
                  onHoldStart: () => _startMove(1, 0),
                  onHoldEnd: _stopMove,
                  onStep: () => _stepMove(1, 0),
                ),
              ],
            ),
            _PtzDirectionButton(
              icon: Icons.keyboard_arrow_down_rounded,
              tooltip: 'Tilt Down',
              onHoldStart: () => _startMove(0, -1),
              onHoldEnd: _stopMove,
              onStep: () => _stepMove(0, -1),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSpeedSelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Motor Speed',
          style: TextStyle(fontSize: 12, color: Colors.white70),
        ),
        const SizedBox(height: 8),
        SegmentedButton<double>(
          segments: const [
            ButtonSegment(value: 0.3, label: Text('Slow')),
            ButtonSegment(value: 0.6, label: Text('Medium')),
            ButtonSegment(value: 1.0, label: Text('Fast')),
          ],
          selected: {_speed},
          onSelectionChanged: (values) {
            if (values.isNotEmpty) {
              setState(() => _speed = values.first);
            }
          },
        ),
      ],
    );
  }
}

class _PtzDirectionButton extends StatefulWidget {
  const _PtzDirectionButton({
    required this.icon,
    required this.tooltip,
    required this.onHoldStart,
    required this.onHoldEnd,
    required this.onStep,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onHoldStart;
  final VoidCallback onHoldEnd;
  final VoidCallback onStep;

  @override
  State<_PtzDirectionButton> createState() => _PtzDirectionButtonState();
}

class _PtzDirectionButtonState extends State<_PtzDirectionButton> {
  bool _focused = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.tooltip,
      child: Focus(
        onFocusChange: (focused) => setState(() => _focused = focused),
        onKeyEvent: (node, event) {
          if (event is KeyDownEvent &&
              (event.logicalKey == LogicalKeyboardKey.select ||
                  event.logicalKey == LogicalKeyboardKey.enter ||
                  event.logicalKey == LogicalKeyboardKey.numpadEnter ||
                  event.logicalKey == LogicalKeyboardKey.space)) {
            widget.onStep();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: GestureDetector(
          onTapDown: (_) {
            setState(() => _pressed = true);
            widget.onHoldStart();
          },
          onTapUp: (_) {
            setState(() => _pressed = false);
            widget.onHoldEnd();
          },
          onTapCancel: () {
            if (_pressed) {
              setState(() => _pressed = false);
              widget.onHoldEnd();
            }
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 100),
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              color: _pressed
                  ? const Color(0xFF00D4FF)
                  : const Color(0xFF1A2535),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: _focused
                    ? const Color(0xFF00D4FF)
                    : Colors.white24,
                width: _focused ? 2.5 : 1.0,
              ),
            ),
            child: Icon(
              widget.icon,
              size: 32,
              color: _pressed ? Colors.black : Colors.white,
            ),
          ),
        ),
      ),
    );
  }
}
