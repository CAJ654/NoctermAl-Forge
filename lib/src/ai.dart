import 'dart:convert';
import 'dart:io';

import 'core.dart';

/// Local transformer model served by Ollama (http://localhost:11434) — nothing leaves the machine.
/// Configure with DARTFORGE_MODEL (default gemma4:latest) and OLLAMA_HOST.
/// Every call is appended to .dartforge/traces.jsonl, which the Tool-Call Tracer reads.
class Ai {
  Ai(this.project);
  final Project project;

  static final model = Platform.environment['DARTFORGE_MODEL'] ?? 'gemma4:latest';
  static final host = () {
    final h = Platform.environment['OLLAMA_HOST'] ?? 'http://localhost:11434';
    return h.startsWith('http') ? h : 'http://$h'; // OLLAMA_HOST is often bare host:port
  }();
  File get traceFile => File('${project.dataDir.path}/traces.jsonl');

  Future<String> ask(String name, String prompt, {String? system}) async {
    final sw = Stopwatch()..start();
    final client = HttpClient();
    String text;
    var status = 'ok';
    int? inTok, outTok;
    try {
      final req = await client.postUrl(Uri.parse('$host/api/chat'));
      req.headers.contentType = ContentType.json;
      req.add(utf8.encode(jsonEncode({
        'model': model,
        'stream': false,
        'think': false, // gemma4 thinks by default: ~20x more tokens for short commit/PR text

        // Ollama's default window is small and silently drops the start of long prompts (diffs, files).
        'options': {'num_ctx': 32768},
        'messages': [
          if (system != null) {'role': 'system', 'content': system},
          {'role': 'user', 'content': prompt},
        ],
      })));
      final res = await req.close();
      final body = jsonDecode(await res.transform(utf8.decoder).join()) as Map<String, dynamic>;
      inTok = body['prompt_eval_count'] as int?;
      outTok = body['eval_count'] as int?;
      if (res.statusCode != 200) {
        status = 'http ${res.statusCode}';
        text = 'AI error ${res.statusCode}: ${body['error'] ?? body}'
            '${res.statusCode == 404 ? '\nPull the model first: ollama pull $model' : ''}';
      } else {
        text = ((body['message'] as Map?)?['content'] as String? ?? '').trim();
        if (body['done_reason'] == 'length') text += '\n\n[truncated: hit length limit]';
      }
    } on SocketException {
      status = 'error';
      text = 'AI unavailable: no Ollama server at $host. Start it with `ollama serve`.';
    } catch (e) {
      status = 'error';
      text = 'AI request failed: $e';
    } finally {
      client.close();
    }
    traceFile.writeAsStringSync(
        '${jsonEncode({
              'ts': DateTime.now().toIso8601String(),
              'name': name,
              'model': model,
              'ms': sw.elapsedMilliseconds,
              'status': status,
              'input_tokens': inTok,
              'output_tokens': outTok,
              'prompt': prompt,
              'output': text,
            })}\n',
        mode: FileMode.append);
    return text;
  }
}
