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

  final _nameFocus = FocusNode();
  final _ipFocus = FocusNode();
  final _userFocus = FocusNode();
  final _passFocus = FocusNode();
  final _rtspFocus = FocusNode();
  final _onvifFocus = FocusNode();
  final _saveFocus = FocusNode();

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
    _nameFocus.dispose();
    _ipFocus.dispose();
    _userFocus.dispose();
    _passFocus.dispose();
    _rtspFocus.dispose();
    _onvifFocus.dispose();
    _saveFocus.dispose();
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

  InputDecoration _fieldDecoration({
    required String label,
    String? hint,
    IconData? icon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      prefixIcon: icon != null ? Icon(icon, size: 18) : null,
      suffixIcon: suffixIcon,
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFF00D4FF), width: 2.2),
      ),
    );
  }

  Widget _buildNameField() {
    return TextFormField(
      controller: _nameController,
      focusNode: _nameFocus,
      textInputAction: TextInputAction.next,
      onFieldSubmitted: (_) => _ipFocus.requestFocus(),
      decoration: _fieldDecoration(
        label: 'Camera Name',
        hint: 'Living Room C210',
        icon: Icons.videocam_rounded,
      ),
      validator: (v) =>
          (v == null || v.trim().isEmpty) ? 'Enter a name' : null,
    );
  }

  Widget _buildIpField() {
    return TextFormField(
      controller: _ipController,
      focusNode: _ipFocus,
      textInputAction: TextInputAction.next,
      onFieldSubmitted: (_) => _userFocus.requestFocus(),
      decoration: _fieldDecoration(
        label: 'Local IP Address',
        hint: '192.168.1.157',
        icon: Icons.lan_rounded,
      ),
      keyboardType: TextInputType.url,
      validator: (v) =>
          (v == null || v.trim().isEmpty) ? 'Enter IP address' : null,
    );
  }

  Widget _buildUserField() {
    return TextFormField(
      controller: _userController,
      focusNode: _userFocus,
      textInputAction: TextInputAction.next,
      onFieldSubmitted: (_) => _passFocus.requestFocus(),
      decoration: _fieldDecoration(
        label: 'Camera Account User',
        icon: Icons.person_rounded,
      ),
      validator: (v) =>
          (v == null || v.trim().isEmpty) ? 'Enter username' : null,
    );
  }

  Widget _buildPassField() {
    return TextFormField(
      controller: _passController,
      focusNode: _passFocus,
      obscureText: _obscurePassword,
      textInputAction: TextInputAction.done,
      onFieldSubmitted: (_) => _saveFocus.requestFocus(),
      decoration: _fieldDecoration(
        label: 'Camera Account Password',
        icon: Icons.lock_rounded,
        suffixIcon: ExcludeFocus(
          child: IconButton(
            onPressed: () =>
                setState(() => _obscurePassword = !_obscurePassword),
            icon: Icon(
              _obscurePassword
                  ? Icons.visibility_rounded
                  : Icons.visibility_off_rounded,
              size: 18,
            ),
          ),
        ),
      ),
      validator: (v) =>
          (v == null || v.isEmpty) ? 'Enter password' : null,
    );
  }

  Widget _buildPortsRow() {
    return Row(
      children: [
        Expanded(
          child: TextFormField(
            controller: _rtspPortController,
            focusNode: _rtspFocus,
            textInputAction: TextInputAction.next,
            onFieldSubmitted: (_) => _onvifFocus.requestFocus(),
            decoration: _fieldDecoration(label: 'RTSP Port', hint: '554'),
            keyboardType: TextInputType.number,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: TextFormField(
            controller: _onvifPortController,
            focusNode: _onvifFocus,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _saveFocus.requestFocus(),
            decoration: _fieldDecoration(label: 'ONVIF Port', hint: '2020'),
            keyboardType: TextInputType.number,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existingCamera != null;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final useTwoColumns = screenWidth >= 600;

    return AlertDialog(
      backgroundColor: const Color(0xFF131B26),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
      titlePadding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
      contentPadding: const EdgeInsets.fromLTRB(20, 6, 20, 10),
      actionsPadding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      title: Row(
        children: [
          Text(
            isEdit ? 'Edit Tapo Camera' : 'Add Tapo Camera',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Text(
              'Use Tapo App -> Advanced -> Camera Account',
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: Colors.white54),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: useTwoColumns ? 640 : 420,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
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
                const SizedBox(height: 10),
                if (useTwoColumns) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: _buildNameField()),
                      const SizedBox(width: 10),
                      Expanded(child: _buildIpField()),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: _buildUserField()),
                      const SizedBox(width: 10),
                      Expanded(child: _buildPassField()),
                    ],
                  ),
                ] else ...[
                  _buildNameField(),
                  const SizedBox(height: 10),
                  _buildIpField(),
                  const SizedBox(height: 10),
                  _buildUserField(),
                  const SizedBox(height: 10),
                  _buildPassField(),
                ],
                const SizedBox(height: 10),
                _buildPortsRow(),
                if (_testMessage != null) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(8),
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
          focusNode: _saveFocus,
          onPressed: _save,
          child: Text(isEdit ? 'Save Changes' : 'Add Camera'),
        ),
      ],
    );
  }
}
