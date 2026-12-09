import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../accessibility/app_accessibility.dart';
import '../models/assistant_message.dart';
import '../providers/assistant_provider.dart';
import '../providers/connectivity_provider.dart';
import '../providers/settings_provider.dart';
import 'privacy_settings_screen.dart';

/// Brain 3: a photo and a question, answered by the configured multimodal AI.
class AiAssistantScreen extends StatefulWidget {
  const AiAssistantScreen({super.key, this.autoDescribe = false});

  final bool autoDescribe;

  @override
  State<AiAssistantScreen> createState() => _AiAssistantScreenState();
}

class _AiAssistantScreenState extends State<AiAssistantScreen> {
  final TextEditingController _question = TextEditingController();
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final settings = context.read<SettingsProvider>().settings;
      final assistant = context.read<AssistantProvider>();
      await assistant.configure(settings);
      await assistant.initializeCamera();
      if (widget.autoDescribe && mounted) {
        await assistant.describeScene();
      }
    });
  }

  @override
  void dispose() {
    _question.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _question.text;
    if (text.trim().isEmpty) return;
    _question.clear();
    await context.read<AssistantProvider>().ask(text);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final assistant = context.watch<AssistantProvider>();
    final settings = context.watch<SettingsProvider>().settings;
    final online = context.watch<ConnectivityProvider>().isOnline;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Ask AI'),
        actions: [
          IconButton(
            tooltip: 'Clear conversation',
            icon: const Icon(Icons.delete_sweep_outlined),
            onPressed: assistant.clearConversation,
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (!settings.cloudAiEnabled || !online)
              Container(
                width: double.infinity,
                color: theme.colorScheme.errorContainer,
                padding: const EdgeInsets.all(14),
                child: Text(
                  !settings.cloudAiEnabled
                      ? 'Cloud scene understanding is off. Turn it on in the privacy settings.'
                      : 'You are offline. Scene understanding needs the internet. Offline obstacle detection still works.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onErrorContainer,
                  ),
                ),
              ),
            Expanded(
              child: ListView(
                padding: A11y.screenPadding,
                children: [
                  if (assistant.messages.isEmpty)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('What can I do?', style: theme.textTheme.titleMedium),
                            const SizedBox(height: 8),
                            Text(
                              'Take a photo of a room, a sign or a monument and ask me about it. '
                              'Try: what is in front of me, where is the entrance, or read this sign.',
                              style: theme.textTheme.bodyMedium,
                            ),
                          ],
                        ),
                      ),
                    ),
                  for (final message in assistant.messages)
                    _MessageBubble(message: message),
                  if (assistant.isThinking)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(
                children: [
                  if (assistant.error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        assistant.error!,
                        style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error),
                      ),
                    ),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _question,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _send(),
                          decoration: const InputDecoration(
                            labelText: 'Ask about the scene',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        tooltip: 'Ask by voice',
                        onPressed: assistant.isThinking ? null : assistant.askByVoice,
                        icon: const Icon(Icons.mic_none),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        tooltip: 'Send question',
                        onPressed: assistant.isThinking ? null : _send,
                        icon: const Icon(Icons.send),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: assistant.isCameraReady && !assistant.isThinking
                        ? assistant.describeScene
                        : null,
                    icon: const Icon(Icons.photo_camera_outlined),
                    label: const Text('Describe what the camera sees'),
                  ),
                  if (!settings.cloudAiEnabled)
                    TextButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(builder: (_) => const PrivacySettingsScreen()),
                      ),
                      child: const Text('Open privacy settings'),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message});

  final AssistantMessage message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isUser = message.author == MessageAuthor.user;
    final scheme = theme.colorScheme;
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Semantics(
        label: '${isUser ? 'You said' : 'Assistant said'}: ${message.text}',
        child: Container(
          constraints: const BoxConstraints(maxWidth: 520),
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: message.isError
                ? scheme.errorContainer
                : isUser
                    ? scheme.secondaryContainer
                    : scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Text(
            message.text,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: message.isError
                  ? scheme.onErrorContainer
                  : isUser
                      ? scheme.onSecondaryContainer
                      : scheme.onSurface,
            ),
          ),
        ),
      ),
    );
  }
}
