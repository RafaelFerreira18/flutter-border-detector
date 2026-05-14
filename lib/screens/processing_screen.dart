import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:gal/gal.dart';
import 'package:intl/intl.dart';
import '../services/image_processor.dart';
import '../services/location_service.dart';

enum _ViewMode { original, grayscale, edges }

class ProcessingScreen extends StatefulWidget {
  final Uint8List imageBytes;

  const ProcessingScreen({super.key, required this.imageBytes});

  @override
  State<ProcessingScreen> createState() => _ProcessingScreenState();
}

class _ProcessingScreenState extends State<ProcessingScreen> {
  // ── State ──────────────────────────────────────────────────────────────────
  ProcessingResult? _result;
  bool _processing = true;
  String? _error;

  _ViewMode _viewMode = _ViewMode.edges;
  double _threshold = 40;

  // Metadados
  String _capturedAt = '';
  LocationInfo? _location;

  // Para reprocessamento por threshold
  bool _reprocessing = false;

  @override
  void initState() {
    super.initState();
    _capturedAt =
        DateFormat("dd/MM/yyyy 'às' HH:mm:ss").format(DateTime.now());
    _initAsync();
  }

  Future<void> _initAsync() async {
    // Processa imagem e busca localização em paralelo
    final futures = await Future.wait([
      processImage(widget.imageBytes, _threshold.toInt()),
      getCurrentLocation(),
    ]);

    if (!mounted) return;
    setState(() {
      _result = futures[0] as ProcessingResult;
      _location = futures[1] as LocationInfo?;
      _processing = false;
    });
  }

  // Reprocessa apenas as bordas quando o threshold muda
  Future<void> _reprocessEdges(double newThreshold) async {
    if (_result == null) return;
    setState(() {
      _threshold = newThreshold;
      _reprocessing = true;
    });

    try {
      final newResult =
          await processImage(widget.imageBytes, newThreshold.toInt());
      if (!mounted) return;
      setState(() {
        _result = newResult;
        _reprocessing = false;
      });
    } catch (_) {
      if (mounted) setState(() => _reprocessing = false);
    }
  }

  // Salva a imagem atualmente visível na galeria
  Future<void> _saveImage() async {
    if (_result == null) return;

    // gal solicita as permissões internamente no Android 13+
    final hasAccess = await Gal.hasAccess(toAlbum: false);
    if (!hasAccess) {
      final granted = await Gal.requestAccess(toAlbum: false);
      if (!granted) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Permissão negada para salvar na galeria.'),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }
    }

    final Uint8List bytes;
    final String suffix;
    switch (_viewMode) {
      case _ViewMode.original:
        bytes = _result!.originalBytes;
        suffix = 'original';
      case _ViewMode.grayscale:
        bytes = _result!.grayscaleBytes;
        suffix = 'cinza';
      case _ViewMode.edges:
        bytes = _result!.edgeBytes;
        suffix = 'bordas';
    }

    final fileName =
        'detector_bordas_${suffix}_${DateFormat('yyyyMMdd_HHmmss').format(DateTime.now())}';

    try {
      await Gal.putImageBytes(bytes, name: fileName);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Imagem salva na galeria!'),
          backgroundColor: Color(0xFF238636),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('Erro ao salvar: $e'),
            backgroundColor: Colors.red),
      );
    }
  }

  // ── Helpers UI ─────────────────────────────────────────────────────────────
  Uint8List get _currentBytes {
    if (_result == null) return widget.imageBytes;
    return switch (_viewMode) {
      _ViewMode.original => _result!.originalBytes,
      _ViewMode.grayscale => _result!.grayscaleBytes,
      _ViewMode.edges => _result!.edgeBytes,
    };
  }

  String get _viewLabel => switch (_viewMode) {
        _ViewMode.original => 'Imagem Original',
        _ViewMode.grayscale => 'Tons de Cinza',
        _ViewMode.edges => 'Bordas Detectadas',
      };

  String get _techniqueDescription => switch (_viewMode) {
        _ViewMode.original => 'Imagem capturada sem processamento.',
        _ViewMode.grayscale =>
          'Conversão para escala de cinza usando a fórmula de luminância:\n'
              'L = 0.299·R + 0.587·G + 0.114·B',
        _ViewMode.edges =>
          'Operador Sobel 3×3 aplicado sobre a imagem em tons de cinza.\n'
              'Calcula o gradiente Gx (horizontal) e Gy (vertical),\n'
              'produzindo bordas onde |Gx|+|Gy| > threshold (${_threshold.toInt()}).',
      };

  // ── Build ──────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0D1117),
      appBar: AppBar(
        backgroundColor: const Color(0xFF161B22),
        title: const Text('Resultado',
            style: TextStyle(
                color: Colors.white, fontWeight: FontWeight.bold)),
        iconTheme: const IconThemeData(color: Colors.white),
        elevation: 0,
        actions: [
          if (_result != null)
            IconButton(
              tooltip: 'Salvar imagem',
              icon: const Icon(Icons.save_alt, color: Color(0xFF58A6FF)),
              onPressed: _saveImage,
            ),
        ],
      ),
      body: _processing
          ? _buildLoading()
          : _error != null
              ? _buildError()
              : _buildContent(),
    );
  }

  Widget _buildLoading() {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(color: Color(0xFF58A6FF)),
          SizedBox(height: 16),
          Text('Processando imagem…',
              style: TextStyle(color: Colors.white70, fontSize: 15)),
          SizedBox(height: 6),
          Text('Aplicando filtro Sobel…',
              style: TextStyle(color: Colors.white38, fontSize: 13)),
        ],
      ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          'Erro: $_error',
          style: const TextStyle(color: Colors.red, fontSize: 15),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }

  Widget _buildContent() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Seletor de visualização ────────────────────────────────────────
          _buildViewToggle(),
          const SizedBox(height: 16),

          // ── Imagem ────────────────────────────────────────────────────────
          Stack(
            alignment: Alignment.center,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.memory(
                  _currentBytes,
                  fit: BoxFit.contain,
                  width: double.infinity,
                  errorBuilder: (context, error, stack) => const Icon(Icons.broken_image,
                      size: 80, color: Colors.white38),
                ),
              ),
              if (_reprocessing)
                Container(
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: const EdgeInsets.all(20),
                  child: const CircularProgressIndicator(
                      color: Color(0xFF58A6FF)),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            _viewLabel,
            textAlign: TextAlign.center,
            style: const TextStyle(
                color: Colors.white54,
                fontSize: 13,
                fontStyle: FontStyle.italic),
          ),
          const SizedBox(height: 20),

          // ── Slider de threshold (apenas no modo bordas) ───────────────────
          if (_viewMode == _ViewMode.edges) _buildThresholdSlider(),

          // ── Painel de informações ─────────────────────────────────────────
          _buildInfoPanel(),
        ],
      ),
    );
  }

  Widget _buildViewToggle() {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF161B22),
        borderRadius: BorderRadius.circular(12),
        border:
            Border.all(color: const Color(0xFF30363D), width: 1),
      ),
      padding: const EdgeInsets.all(6),
      child: Row(
        children: [
          _ToggleBtn(
            label: 'Original',
            icon: Icons.image_outlined,
            active: _viewMode == _ViewMode.original,
            onTap: () => setState(() => _viewMode = _ViewMode.original),
          ),
          _ToggleBtn(
            label: 'Cinza',
            icon: Icons.tonality,
            active: _viewMode == _ViewMode.grayscale,
            onTap: () => setState(() => _viewMode = _ViewMode.grayscale),
          ),
          _ToggleBtn(
            label: 'Bordas',
            icon: Icons.filter_center_focus,
            active: _viewMode == _ViewMode.edges,
            onTap: () => setState(() => _viewMode = _ViewMode.edges),
          ),
        ],
      ),
    );
  }

  Widget _buildThresholdSlider() {
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF161B22),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF30363D), width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Threshold do Sobel',
                  style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 14)),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF1F6FEB),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  _threshold.toInt().toString(),
                  style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 14),
                ),
              ),
            ],
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: const Color(0xFF1F6FEB),
              thumbColor: const Color(0xFF58A6FF),
              overlayColor: const Color(0x301F6FEB),
              inactiveTrackColor: const Color(0xFF30363D),
            ),
            child: Slider(
              value: _threshold,
              min: 0,
              max: 255,
              divisions: 255,
              onChangeEnd: _reprocessEdges,
              onChanged: (v) => setState(() => _threshold = v),
            ),
          ),
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('0 — mais bordas',
                  style: TextStyle(color: Colors.white38, fontSize: 11)),
              Text('255 — menos bordas',
                  style: TextStyle(color: Colors.white38, fontSize: 11)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildInfoPanel() {
    final res = _result;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF161B22),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF30363D), width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Título
          const Row(
            children: [
              Icon(Icons.info_outline, color: Color(0xFF58A6FF), size: 18),
              SizedBox(width: 8),
              Text('Informações do processamento',
                  style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 14)),
            ],
          ),
          const Divider(color: Color(0xFF30363D), height: 20),

          // Técnica
          _InfoTile(
            icon: Icons.info_outline,
            label: 'Técnica atual',
            value: _viewLabel,
          ),
          _InfoTile(
            icon: Icons.description_outlined,
            label: 'Descrição',
            value: _techniqueDescription,
          ),
          if (res != null)
            _InfoTile(
              icon: Icons.photo_size_select_actual_outlined,
              label: 'Dimensões',
              value: '${res.width} × ${res.height} px',
            ),

          const Divider(color: Color(0xFF30363D), height: 20),

          // Metadados
          _InfoTile(
            icon: Icons.access_time,
            label: 'Capturada em',
            value: _capturedAt,
          ),
          _InfoTile(
            icon: Icons.location_on_outlined,
            label: 'Localização',
            value: _location?.displayString ?? 'Não disponível',
          ),
          if (_location != null)
            _InfoTile(
              icon: Icons.map_outlined,
              label: 'Coordenadas',
              value:
                  '${_location!.latitude.toStringAsFixed(6)}, ${_location!.longitude.toStringAsFixed(6)}',
            ),

          const SizedBox(height: 16),

          // Botão salvar
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF238636),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              icon: const Icon(Icons.save_alt),
              label: const Text('Salvar imagem atual na galeria',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              onPressed: _saveImage,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Widgets auxiliares ─────────────────────────────────────────────────────────

class _ToggleBtn extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;

  const _ToggleBtn({
    required this.label,
    required this.icon,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: active ? const Color(0xFF1F6FEB) : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon,
                  color: active ? Colors.white : Colors.white38, size: 20),
              const SizedBox(height: 4),
              Text(label,
                  style: TextStyle(
                    color: active ? Colors.white : Colors.white38,
                    fontSize: 12,
                    fontWeight:
                        active ? FontWeight.bold : FontWeight.normal,
                  )),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _InfoTile(
      {required this.icon, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: const Color(0xFF58A6FF)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: const TextStyle(
                        color: Colors.white54, fontSize: 11)),
                Text(value,
                    style: const TextStyle(
                        color: Colors.white, fontSize: 13)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
