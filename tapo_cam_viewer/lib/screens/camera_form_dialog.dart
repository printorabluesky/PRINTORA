import 'package:flutter/material.dart';

import '../models/camera_config.dart';
import '../services/onvif_ptz_service.dart';

class CameraFormDialog extends StatefulWidget {
  const CameraFormDialog({
    super.key,
    required this.onvifService,
    this.existingCamera,
    this.prefilledIp,
    this.prefilledOnvifPort,
  });

  final OnvifPtzService onvifService;
  final CameraConfig? existingCamera;
  final String? prefilledIp;
  final int? prefilledOnvifPort;

  @override
  State<CameraFormDialog> createState() => _CameraFormDialogState();
}

class _CameraFormDialogState extends State<CameraFormDialog> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameController;
  late final TextEditingController _ipController;
  late final TextEditingController _userController;
  late final TextEditingController _passController;
  late final TextEditingController _rtspPortController;
  late final TextEditingController _onvifPortController;

  late CameraModel _model;
  bool _obscurePassword = true;
  bool _testing = false;
  String? _testMessage;
  bool _testSuccess = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingCamera;
    _model = existing?.model ?? CameraModel.tapoC210;
    _nameController = TextEditingController(
      text: existing?.name ?? _model.label,
    );
    _ipController = TextEditingController(
      text: existing?.ipAddress ?? widget.prefilledIp ?? '',
    );
    _userController = TextEditingController(text: existing?.username ?? '');
    _passController = TextEditingController(text: existing?.password ?? '');
    _rtspPortController = TextEditingController(
      text: (existing?.rtspPort ?? _model.defaultRtspPort).toString(),
    );
    _onvifPortController = TextEditingController(
      text: (existing?.onvifPort ??
              widget.prefilledOnvifPort ??
              _model.defaultOnvifPort)
          .toString(),
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _ipController.dispose();
    _userController.dispose();
    _passController.dispose();
    _rtspPortController.dispose();
    _onvifPortController.dispose();
    super.dispose();
  }

  CameraConfig _buildDraftConfig() {
    return CameraConfig(
      id: widget.existingCamera?.id ??
          DateTime.now().microsecondsSinceEpoch.toString(),
      name: _nameController.text.trim(),
      model: _model,
      ipAddress: _ipController.text.trim(),
      username: _userController.text.trim(),
      password: _passController.text,
      rtspPort: int.tryParse(_rtspPortController.text.trim()) ?? 554,
      onvifPort: int.tryParse(_onvifPortController.text.trim()) ?? 2020,
      hdStreamPath: _model.defaultHdPath,
      sdStreamPath: _model.defaultSdPath,
      muted: widget.existingCamera?.muted ?? true,
    );
  }

  Future<void> _testOnvif() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _testing = true;
      _testMessage = null;
      _testSuccess = false;
    });

    try {
      final result = await widget.onvifService.testConnection(
        _buildDraftConfig(),
      );
      if (!mounted) return;
      setState(() {
        _testing = false;
        _testSuccess = true;
        _testMessage = result;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _testing = false;
        _testSuccess = false;
        _testMessage = e.toString();
      });
    }
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.of(context).pop(_buildDraftConfig());
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existingCamera != null;
    return AlertDialog(
      backgroundColor: const Color(0xFF131B26),
      title: Text(isEdit ? 'Edit Tapo Camera' : 'Add Tapo Camera'),
      content: SizedBox(
        width: 460,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF00D4FF).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: const Color(0xFF00D4FF).withValues(alpha: 0.35),
                    ),
                  ),
                  child: const Text(
                    'Tapo Setup: In Tapo App -> Camera Settings -> Advanced Settings -> Camera Account, create a local username & password.',
                    style: TextStyle(fontSize: 12, color: Colors.white70),
                  ),
                ),
                const SizedBox(height: 14),
                SegmentedButton<CameraModel>(
                  segments: const [
                    ButtonSegment(
                      value: CameraModel.tapoC210,
                      label: Text('Tapo C210'),
                    ),
                    ButtonSegment(
                      value: CameraModel.tapoC212,
                      label: Text('Tapo C212'),
                    ),
                    ButtonSegment(
                      value: CameraModel.genericOnvif,
                      label: Text('ONVIF'),
                    ),
                  ],
                  selected: {_model},
                  onSelectionChanged: (selected) {
                    if (selected.isEmpty) return;
                    final next = selected.first;
                    setState(() {
                      if (_nameController.text == _model.label) {
                        _nameController.text = next.label;
                      }
                      _model = next;
                    });
                  },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _nameController,
                  decoration: const InputDecoration(
                    labelText: 'Camera Name',
                    hintText: 'e.g. Living Room C210',
                    prefixIcon: Icon(Icons.videocam_rounded),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Enter a name' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _ipController,
                  decoration: const InputDecoration(
                    labelText: 'Local IP Address',
                    hintText: 'e.g. 192.168.0.105',
                    prefixIcon: Icon(Icons.lan_rounded),
                  ),
                  keyboardType: TextInputType.url,
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Enter IP address' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _userController,
                  decoration: const InputDecoration(
                    labelText: 'Tapo Camera Account Username',
                    prefixIcon: Icon(Icons.person_rounded),
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Enter Camera Account username'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _passController,
                  obscureText: _obscurePassword,
                  decoration: InputDecoration(
                    labelText: 'Tapo Camera Account Password',
                    prefixIcon: const Icon(Icons.lock_rounded),
                    suffixIcon: IconButton(
                      onPressed: () =>
                          setState(() => _obscurePassword = !_obscurePassword),
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_rounded
                            : Icons.visibility_off_rounded,
                      ),
                    ),
                  ),
                  validator: (v) => (v == null || v.isEmpty)
                      ? 'Enter Camera Account password'
                      : null,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _rtspPortController,
                        decoration: const InputDecoration(
                          labelText: 'RTSP Port',
                          hintText: '554',
                        ),
                        keyboardType: TextInputType.number,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _onvifPortController,
                        decoration: const InputDecoration(
                          labelText: 'ONVIF Port',
                          hintText: '2020',
                        ),
                        keyboardType: TextInputType.number,
                      ),
                    ),
                  ],
                ),
                if (_testMessage != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: (_testSuccess ? Colors.green : Colors.redAccent)
                          .withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: _testSuccess ? Colors.green : Colors.redAccent,
                      ),
                    ),
                    child: Text(
                      _testMessage!,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        OutlinedButton.icon(
          onPressed: _testing ? null : _testOnvif,
          icon: _testing
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.wifi_tethering_rounded, size: 18),
          label: const Text('Test ONVIF'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _save,
          child: Text(isEdit ? 'Save Changes' : 'Add Camera'),
        ),
      ],
    );
  }
}
