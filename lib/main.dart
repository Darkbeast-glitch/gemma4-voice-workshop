import 'dart:convert';
// Needed in TODO 2 to verify the sideloaded model file exists.
// ignore: unused_import
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_edge_ai/flutter_edge_ai.dart';
// Needed in TODO 1 to register LiteRtLmEngine() at startup.
// ignore: unused_import
import 'package:flutter_edge_ai_litertlm/flutter_edge_ai_litertlm.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

enum InferenceMode { onDevice, backend }

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // ============================================================================
  // TODO 1: Initialize FlutterEdgeAi and register the LiteRT-LM native engine.
  // (Android On-Device Track — skip if you are using Backend Mode on iPhone)
  //
  // Before calling runApp(), you must initialize FlutterEdgeAi and register
  // LiteRtLmEngine() as the inference engine so the app can run Gemma 4
  // .litertlm bundles locally on the device.
  //
  // Hint - uncomment below
  // await FlutterEdgeAi.initialize(
  //   inferenceEngines: const [LiteRtLmEngine()],
  // );
  // ============================================================================

  runApp(const GemmaVoiceApp());
}

class GemmaVoiceApp extends StatelessWidget {
  const GemmaVoiceApp({super.key});

  static const Color _backgroundColor = Color(0xFFFAF9F6);
  static const Color _primaryColor = Color(0xFF0F766E);

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: _primaryColor,
      primary: _primaryColor,
      surface: Colors.white,
    );

    return MaterialApp(
      title: 'Gemma 4 Offline Voice',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: colorScheme,
        scaffoldBackgroundColor: _backgroundColor,
        appBarTheme: const AppBarTheme(
          backgroundColor: _backgroundColor,
          foregroundColor: Color(0xFF134E4A),
          elevation: 0,
          scrolledUnderElevation: 0,
          centerTitle: false,
        ),
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 2,
          shadowColor: Colors.black.withValues(alpha: 0.08),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          margin: EdgeInsets.zero,
        ),
      ),
      home: const VoiceAssistantScreen(),
    );
  }
}

class VoiceAssistantScreen extends StatefulWidget {
  const VoiceAssistantScreen({super.key});

  @override
  State<VoiceAssistantScreen> createState() => _VoiceAssistantScreenState();
}

class _VoiceAssistantScreenState extends State<VoiceAssistantScreen> {
  final FlutterTts _tts = FlutterTts();
  final TextEditingController _promptController = TextEditingController(
    text: 'Explain On-Device AI in two simple sentences.',
  );
  final TextEditingController _backendUrlController = TextEditingController(
    text: 'http://127.0.0.1:8000',
  );

  // Default to On-Device on Android & iPhone, and Backend on Desktop / Web.
  late InferenceMode _mode =
      (!kIsWeb &&
          (defaultTargetPlatform == TargetPlatform.android ||
              defaultTargetPlatform == TargetPlatform.iOS))
      ? InferenceMode.onDevice
      : InferenceMode.backend;

  // Updated in TODO 2 & TODO 3 during the workshop.
  // ignore: prefer_final_fields
  InferenceModel? _model;
  // ignore: prefer_final_fields
  bool _isModelReady = false;
  bool _isBackendReady = false;
  bool _isCheckingBackend = false;
  // ignore: prefer_final_fields
  bool _isGenerating = false;
  bool _isSpeaking = false;
  // ignore: prefer_final_fields
  String _statusText = 'Initializing...';
  // ignore: prefer_final_fields
  String _responseText = '';
  double _speechRate = 0.5;

  bool get _isReady =>
      _mode == InferenceMode.onDevice ? _isModelReady : _isBackendReady;

  @override
  void initState() {
    super.initState();
    _initTtsHandlers();
    if (_mode == InferenceMode.onDevice) {
      _loadGemmaModel();
    } else {
      _checkBackendHealth();
    }
  }

  void _initTtsHandlers() {
    _tts.setStartHandler(() {
      if (!mounted) return;
      setState(() => _isSpeaking = true);
    });
    _tts.setCompletionHandler(() {
      if (!mounted) return;
      setState(() => _isSpeaking = false);
    });
    _tts.setCancelHandler(() {
      if (!mounted) return;
      setState(() => _isSpeaking = false);
    });
    _tts.setErrorHandler((_) {
      if (!mounted) return;
      setState(() => _isSpeaking = false);
    });
  }

  Future<void> _toggleSpeak() async {
    if (_isSpeaking) {
      await _tts.stop();
      if (mounted) {
        setState(() => _isSpeaking = false);
      }
      return;
    }

    final text = _responseText.trim();
    if (text.isEmpty) return;
    await _tts.setSpeechRate(_speechRate);
    await _tts.speak(text);
  }

  @override
  void dispose() {
    _promptController.dispose();
    _backendUrlController.dispose();
    _tts.stop();
    _model?.close();
    super.dispose();
  }

  // Used in TODO 2.
  // ignore: unused_element
  Future<String> _resolveOnDeviceModelPath() async {
    const fileName = 'gemma-4-E2B-it.litertlm';
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      final docsDir = await getApplicationDocumentsDirectory();
      return '${docsDir.path}/$fileName';
    }
    return '/data/local/tmp/$fileName';
  }

  Future<void> _loadGemmaModel() async {
    // ==========================================================================
    // TODO 2: Mount and activate the side-loaded Gemma 4 E2B model on the GPU.
    //
    // Steps:
    // 1. Update _statusText to show that the model is loading.
    // 2. Resolve the side-loaded .litertlm path with _resolveOnDeviceModelPath()
    //    (Android: /data/local/tmp/gemma-4-E2B-it.litertlm,
    //     iPhone:  Documents/gemma-4-E2B-it.litertlm via Finder File Sharing).
    // 3. Mount it with FlutterEdgeAi.installModel(...).fromFile(modelPath).install().
    // 4. Activate the model with FlutterEdgeAi.getActiveModel(
    //      maxTokens: 512,
    //      preferredBackend: PreferredBackend.gpu,
    //    ).
    //    Note: Keeping maxTokens at 512 limits the KV-cache memory/compute
    //    budget and prevents thermal throttling or overheating on phones.
    // 5. Store the loaded model in _model, set _isModelReady = true, and update
    //    _statusText to let the user know Gemma 4 E2B is ready offline on GPU.
    //
    // Hint (replace the starter status assignment below during the workshop):
    // setState(() {
    //   _statusText = 'Loading Gemma 4 E2B on GPU...';
    // });
    //
    // try {
    //   final modelPath = await _resolveOnDeviceModelPath();
    //   if (!await File(modelPath).exists()) {
    //     throw Exception('Model not found at $modelPath');
    //   }
    //
    //   await FlutterEdgeAi.installModel(
    //     modelType: ModelType.gemma4,
    //     fileType: ModelFileType.litertlm,
    //   )
    //       .fromFile(modelPath)
    //       .install();
    //
    //   final model = await FlutterEdgeAi.getActiveModel(
    //     maxTokens: 512,
    //     preferredBackend: PreferredBackend.gpu,
    //   );
    //
    //   if (!mounted) return;
    //   setState(() {
    //     _model = model;
    //     _isModelReady = true;
    //     _statusText = 'Gemma 4 E2B ready offline (GPU)';
    //   });
    // } catch (error) {
    //   if (!mounted) return;
    //   setState(() {
    //     _isModelReady = false;
    //     _statusText = 'Failed to load model: $error';
    //   });
    // }
    // ==========================================================================

    if (!mounted) return;
    setState(() {
      _statusText = 'Waiting for TODO 2: Load Gemma 4 E2B in _loadGemmaModel()';
    });
  }

  Uri? _buildBackendUri(String path) {
    final raw = _backendUrlController.text.trim().replaceAll(
      RegExp(r'/+$'),
      '',
    );
    if (raw.isEmpty) return null;
    final parsed = Uri.tryParse(raw);
    if (parsed == null || !parsed.hasScheme || parsed.host.isEmpty) {
      return null;
    }
    return Uri.parse('$raw$path');
  }

  Future<void> _checkBackendHealth() async {
    final uri = _buildBackendUri('/health');
    if (uri == null) {
      setState(() {
        _isBackendReady = false;
        _statusText =
            'Enter a valid Backend URL (e.g. http://192.168.1.10:8000)';
      });
      return;
    }

    setState(() {
      _isCheckingBackend = true;
      _statusText = 'Checking backend at ${uri.host}:${uri.port}...';
    });

    try {
      final response = await http.get(uri).timeout(const Duration(seconds: 5));
      if (!mounted) return;

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final model = data['model'] ?? 'gemma4:e2b';
        final modelInstalled = data['model_installed'] == true;
        setState(() {
          _isBackendReady = modelInstalled;
          _statusText = modelInstalled
              ? 'Backend ready ($model)'
              : 'Backend reachable, but $model is not pulled in Ollama yet';
        });
      } else {
        setState(() {
          _isBackendReady = false;
          _statusText = 'Backend error (HTTP ${response.statusCode})';
        });
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isBackendReady = false;
        _statusText = 'Backend unreachable. Start server.py or check URL.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isCheckingBackend = false;
        });
      }
    }
  }

  Future<void> _generateAndSpeak() async {
    final prompt = _promptController.text.trim();
    if (prompt.isEmpty || _isGenerating) return;

    if (_mode == InferenceMode.backend) {
      await _generateViaBackend(prompt);
      return;
    }

    if (_model == null) return;

    // ==========================================================================
    // TODO 3: Stream Gemma 4 E2B tokens live and speak the response aloud.
    //
    // Steps:
    // 1. Stop any active TTS playback, set _isGenerating = true, and clear
    //    _responseText inside setState().
    // 2. Open a lightweight chat session:
    //      chat = await _model!.createChat(temperature: 0.4);
    // 3. Add the user's prompt as a Message:
    //      await chat.addQueryChunk(Message.text(text: prompt, isUser: true));
    // 4. Stream tokens live into _responseText as they arrive:
    //      final buffer = StringBuffer();
    //      await for (final chunk in chat.generateChatResponseAsync()) {
    //        if (chunk is TextResponse) {
    //          buffer.write(chunk.token);
    //          if (!mounted) break;
    //          setState(() => _responseText = buffer.toString());
    //        }
    //      }
    // 5. Configure speech speed and read the completed response out loud:
    //      await _tts.setSpeechRate(_speechRate);
    //      await _tts.speak(buffer.toString());
    // 6. Always close the chat session in a finally block to free native memory:
    //      await chat?.close();
    //
    // Hint (uncomment during the workshop):
    // await _tts.stop();
    // setState(() {
    //   _isGenerating = true;
    //   _responseText = '';
    // });
    //
    // InferenceChat? chat;
    // final buffer = StringBuffer();
    // try {
    //   chat = await _model!.createChat(temperature: 0.4);
    //   await chat.addQueryChunk(Message.text(text: prompt, isUser: true));
    //
    //   await for (final chunk in chat.generateChatResponseAsync()) {
    //     if (chunk is TextResponse) {
    //       buffer.write(chunk.token);
    //       if (!mounted) break;
    //       setState(() {
    //         _responseText = buffer.toString();
    //       });
    //     }
    //   }
    //
    //   if (buffer.isNotEmpty) {
    //     await _tts.setSpeechRate(_speechRate);
    //     await _tts.speak(buffer.toString());
    //   }
    // } catch (error) {
    //   if (!mounted) return;
    //   setState(() {
    //     _responseText = 'Generation error: $error';
    //   });
    // } finally {
    //   await chat?.close();
    //   if (mounted) {
    //     setState(() {
    //       _isGenerating = false;
    //     });
    //   }
    // }
    // ==========================================================================
  }

  Future<void> _generateViaBackend(String prompt) async {
    final uri = _buildBackendUri('/chat');
    if (uri == null) return;

    await _tts.stop();
    setState(() {
      _isGenerating = true;
      _responseText = '';
    });

    final client = http.Client();
    final buffer = StringBuffer();
    try {
      final request = http.Request('POST', uri)
        ..headers['Content-Type'] = 'application/json'
        ..body = jsonEncode({'prompt': prompt, 'temperature': 0.4});

      final streamedResponse = await client.send(request);
      if (streamedResponse.statusCode != 200) {
        final errorBody = await streamedResponse.stream.bytesToString();
        throw Exception('HTTP ${streamedResponse.statusCode}: $errorBody');
      }

      final lines = streamedResponse.stream
          .transform(utf8.decoder)
          .transform(const LineSplitter());

      await for (final line in lines) {
        if (line.trim().isEmpty) continue;
        final chunk = jsonDecode(line) as Map<String, dynamic>;
        final token = chunk['token'] as String?;
        if (token != null && token.isNotEmpty) {
          buffer.write(token);
          if (!mounted) break;
          setState(() {
            _responseText = buffer.toString();
          });
        }
      }

      if (buffer.isNotEmpty) {
        await _tts.setSpeechRate(_speechRate);
        await _tts.speak(buffer.toString());
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _responseText = 'Backend error: $error';
      });
    } finally {
      client.close();
      if (mounted) {
        setState(() {
          _isGenerating = false;
        });
      }
    }
  }

  void _onModeChanged(InferenceMode newMode) {
    if (newMode == _mode) return;
    setState(() {
      _mode = newMode;
    });
    if (newMode == InferenceMode.onDevice) {
      if (!_isModelReady) {
        _loadGemmaModel();
      } else {
        setState(() {
          _statusText = 'Gemma 4 E2B ready offline (GPU)';
        });
      }
    } else {
      _checkBackendHealth();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Gemma 4 Offline Voice',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          IconButton(
            onPressed: (_isSpeaking || _responseText.trim().isNotEmpty)
                ? _toggleSpeak
                : null,
            icon: Icon(
              _isSpeaking
                  ? Icons.stop_circle_outlined
                  : Icons.play_circle_outline,
            ),
            tooltip: _isSpeaking ? 'Stop Speaking' : 'Play Response',
          ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: (constraints.maxHeight - 24).clamp(
                    0.0,
                    double.infinity,
                  ),
                ),
                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SegmentedButton<InferenceMode>(
                        segments: const [
                          ButtonSegment(
                            value: InferenceMode.onDevice,
                            icon: Icon(Icons.smartphone),
                            label: Text('On-Device'),
                          ),
                          ButtonSegment(
                            value: InferenceMode.backend,
                            icon: Icon(Icons.dns_outlined),
                            label: Text('Backend (Fallback)'),
                          ),
                        ],
                        selected: {_mode},
                        onSelectionChanged: (selection) {
                          _onModeChanged(selection.first);
                        },
                      ),
                      const SizedBox(height: 12),
                      _StatusBanner(
                        isModelReady: _isReady,
                        statusText: _statusText,
                      ),
                      if (_mode == InferenceMode.backend) ...[
                        const SizedBox(height: 12),
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _backendUrlController,
                                    keyboardType: TextInputType.url,
                                    decoration: InputDecoration(
                                      labelText: 'Backend URL',
                                      hintText: 'http://192.168.1.10:8000',
                                      isDense: true,
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                FilledButton.tonal(
                                  onPressed: _isCheckingBackend
                                      ? null
                                      : _checkBackendHealth,
                                  child: _isCheckingBackend
                                      ? const SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Text('Connect'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: TextField(
                            controller: _promptController,
                            maxLines: 3,
                            minLines: 2,
                            textInputAction: TextInputAction.newline,
                            decoration: InputDecoration(
                              labelText: _mode == InferenceMode.onDevice
                                  ? 'Ask Gemma (Works in Airplane Mode)'
                                  : 'Ask Gemma (via Backend)',
                              alignLabelWithHint: true,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'Voice Speed',
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    '${_speechRate.toStringAsFixed(1)}x',
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      color: colorScheme.primary,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                              Slider(
                                value: _speechRate,
                                min: 0.2,
                                max: 0.9,
                                divisions: 7,
                                label: '${_speechRate.toStringAsFixed(1)}x',
                                onChanged: (value) {
                                  setState(() {
                                    _speechRate = value;
                                  });
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        height: 52,
                        child: FilledButton.icon(
                          onPressed: (_isReady && !_isGenerating)
                              ? _generateAndSpeak
                              : null,
                          icon: _isGenerating
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.record_voice_over_outlined),
                          label: const Text(
                            'Generate & Speak',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Expanded(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 140),
                          child: Card(
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: SingleChildScrollView(
                                child: SizedBox(
                                  width: double.infinity,
                                  child: Text(
                                    _responseText.isEmpty
                                        ? 'Your response will stream here and play out loud...'
                                        : _responseText,
                                    style: theme.textTheme.bodyLarge?.copyWith(
                                      height: 1.5,
                                      color: _responseText.isEmpty
                                          ? theme.colorScheme.onSurfaceVariant
                                          : theme.colorScheme.onSurface,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({required this.isModelReady, required this.statusText});

  final bool isModelReady;
  final String statusText;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final accentColor = isModelReady
        ? colorScheme.primary
        : const Color(0xFFB45309);
    final backgroundTint = isModelReady
        ? colorScheme.primary.withValues(alpha: 0.08)
        : const Color(0xFFFEF3C7);

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: backgroundTint,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                isModelReady ? Icons.offline_bolt : Icons.memory,
                color: accentColor,
                size: 24,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                statusText,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF1F2937),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
