import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'app_state.dart';
import 'models.dart';
import 'quit_log.dart';
import 'theme.dart';

/// A minimal Model Context Protocol server (Streamable HTTP transport,
/// JSON responses only) that exposes the tracker to local AI clients.
///
/// - Binds to the IPv4 loopback address only, so it is unreachable from other
///   machines.
/// - Has no authentication. To stop web pages in a local browser from driving
///   it, requests are rejected unless the `Host` header is a loopback name and
///   any `Origin` header is a loopback origin.
///
/// Endpoint: `POST http://127.0.0.1:39217/mcp`
///
/// Runs only while `settings.mcpEnabled` is on; call [sync] after the setting
/// changes. Listeners are notified when [status] changes.
class McpServer extends ChangeNotifier {
  McpServer(this.state);

  static const int port = 39217;
  static const String path = '/mcp';
  static const String url = 'http://127.0.0.1:$port$path';

  static const _latestProtocol = '2025-06-18';
  static const _supportedProtocols = {
    '2025-11-25',
    '2025-06-18',
    '2025-03-26',
    '2024-11-05',
  };
  static const _maxBodyBytes = 1024 * 1024;

  final AppState state;
  HttpServer? _server;

  McpStatus _serverStatus = McpStatus.stopped;
  McpStatus get status => _serverStatus;

  /// Why the last start failed, when [status] is [McpStatus.failed].
  String? error;

  // Start/stop calls are chained so quick toggles can't overlap.
  Future<void> _pending = Future.value();

  /// Starts or stops the server to match `settings.mcpEnabled`.
  Future<void> sync() => _pending = _pending.then((_) async {
        if (state.settings.mcpEnabled) {
          await _start();
        } else {
          await _stop();
        }
      });

  void _setStatus(McpStatus s, [String? err]) {
    if (s == _serverStatus && err == error) return;
    _serverStatus = s;
    error = err;
    notifyListeners();
  }

  Future<void> _start() async {
    if (_server != null) return;
    try {
      final server = await HttpServer.bind(
        InternetAddress.loopbackIPv4,
        port,
        shared: false,
      );
      _server = server;
      server.listen(
        (req) => unawaited(_handleHttp(req)),
        onError: (Object e) => QuitLog.log('mcp: server error: $e'),
      );
      QuitLog.log('mcp: listening on $url');
      _setStatus(McpStatus.running);
    } catch (e) {
      // Most likely the port is taken (e.g. a second app instance). The app
      // is fully usable without the MCP server.
      QuitLog.log('mcp: could not start on port $port: $e');
      _setStatus(McpStatus.failed,
          e is SocketException
              ? 'Could not open port $port. Another program or Tracker '
                  'window may be using it.'
              : '$e');
    }
  }

  Future<void> _stop() async {
    final s = _server;
    _server = null;
    if (s != null) {
      await s.close(force: true);
      QuitLog.log('mcp: stopped');
    }
    _setStatus(McpStatus.stopped);
  }

  // ---- HTTP ---------------------------------------------------------------

  static bool _isLoopbackHost(String host) =>
      host == 'localhost' || host == '127.0.0.1' || host == '[::1]' || host == '::1';

  /// `Host` header value without its port.
  static String _hostName(String hostHeader) {
    if (hostHeader.startsWith('[')) {
      final end = hostHeader.indexOf(']');
      return end == -1 ? hostHeader : hostHeader.substring(0, end + 1);
    }
    final colon = hostHeader.indexOf(':');
    return colon == -1 ? hostHeader : hostHeader.substring(0, colon);
  }

  bool _originAllowed(HttpRequest req) {
    final host = req.headers.value(HttpHeaders.hostHeader);
    if (host == null || !_isLoopbackHost(_hostName(host).toLowerCase())) {
      return false;
    }
    final origin = req.headers.value('origin');
    if (origin == null) return true; // Non-browser clients send no Origin.
    final uri = Uri.tryParse(origin);
    return uri != null && _isLoopbackHost(uri.host.toLowerCase());
  }

  Future<void> _handleHttp(HttpRequest req) async {
    final res = req.response;
    try {
      if (req.uri.path != path) {
        res.statusCode = HttpStatus.notFound;
        return;
      }
      if (!_originAllowed(req)) {
        res.statusCode = HttpStatus.forbidden;
        return;
      }
      if (req.method != 'POST') {
        // No server-initiated SSE stream and no sessions to terminate.
        res
          ..statusCode = HttpStatus.methodNotAllowed
          ..headers.set(HttpHeaders.allowHeader, 'POST');
        return;
      }
      // Requiring JSON also forces browsers to send a CORS preflight, which
      // this server never approves.
      final type = req.headers.contentType;
      if (type == null || type.mimeType != 'application/json') {
        res.statusCode = HttpStatus.unsupportedMediaType;
        return;
      }
      if (req.contentLength > _maxBodyBytes) {
        res.statusCode = HttpStatus.requestEntityTooLarge;
        return;
      }

      final bytes = <int>[];
      await for (final chunk in req) {
        bytes.addAll(chunk);
        if (bytes.length > _maxBodyBytes) {
          res.statusCode = HttpStatus.requestEntityTooLarge;
          return;
        }
      }

      Object? body;
      try {
        body = jsonDecode(utf8.decode(bytes));
      } on FormatException {
        _writeJson(res, _error(null, -32700, 'Parse error'));
        return;
      }

      if (body is List) {
        if (body.isEmpty) {
          _writeJson(res, _error(null, -32600, 'Invalid Request'));
          return;
        }
        final replies = <Object?>[];
        for (final m in body) {
          final r = await _handleMessage(m);
          if (r != null) replies.add(r);
        }
        if (replies.isEmpty) {
          res.statusCode = HttpStatus.accepted;
        } else {
          _writeJson(res, replies);
        }
        return;
      }

      final reply = await _handleMessage(body);
      if (reply == null) {
        res.statusCode = HttpStatus.accepted;
      } else {
        _writeJson(res, reply);
      }
    } catch (e, st) {
      QuitLog.log('mcp: request failed: $e\n$st');
      try {
        res.statusCode = HttpStatus.internalServerError;
      } catch (_) {}
    } finally {
      try {
        await res.close();
      } catch (_) {}
    }
  }

  void _writeJson(HttpResponse res, Object? body) {
    res
      ..statusCode = HttpStatus.ok
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(body));
  }

  // ---- JSON-RPC -----------------------------------------------------------

  static Map<String, Object?> _error(Object? id, int code, String message) => {
        'jsonrpc': '2.0',
        'id': id,
        'error': {'code': code, 'message': message},
      };

  /// Returns the response for [msg], or null for notifications and responses.
  Future<Map<String, Object?>?> _handleMessage(Object? msg) async {
    if (msg is! Map<String, dynamic> || msg['jsonrpc'] != '2.0') {
      return _error(null, -32600, 'Invalid Request');
    }
    final method = msg['method'];
    if (method is! String) return null; // A response from the client; ignore.
    final hasId = msg.containsKey('id');
    final id = msg['id'];
    if (hasId && id != null && id is! String && id is! num) {
      return _error(null, -32600, 'Invalid Request');
    }
    if (!hasId) return null; // Notification (e.g. notifications/initialized).

    final params = msg['params'] is Map<String, dynamic>
        ? msg['params'] as Map<String, dynamic>
        : <String, dynamic>{};
    try {
      final result = switch (method) {
        'initialize' => _initialize(params),
        'ping' => <String, Object?>{},
        'tools/list' => {'tools': _tools.map((t) => t.describe()).toList()},
        'tools/call' => _callTool(params),
        _ => throw _RpcError(-32601, 'Method not found: $method'),
      };
      return {'jsonrpc': '2.0', 'id': id, 'result': result};
    } on _RpcError catch (e) {
      return _error(id, e.code, e.message);
    } catch (e, st) {
      QuitLog.log('mcp: $method failed: $e\n$st');
      return _error(id, -32603, 'Internal error');
    }
  }

  Map<String, Object?> _initialize(Map<String, dynamic> params) {
    final requested = params['protocolVersion'];
    final version = _supportedProtocols.contains(requested)
        ? requested as String
        : _latestProtocol;
    return {
      'protocolVersion': version,
      'capabilities': {
        'tools': {'listChanged': false},
      },
      // Keep in sync with the version in pubspec.yaml.
      'serverInfo': {'name': 'tracker', 'version': '1.3.1'},
      'instructions':
          'Controls the Tracker time tracker: start, pause, resume and stop '
              'the timer, manage projects, read history and drive the pomodoro.',
    };
  }

  Map<String, Object?> _callTool(Map<String, dynamic> params) {
    final name = params['name'];
    final tool = _tools.where((t) => t.name == name).firstOrNull;
    if (tool == null) throw _RpcError(-32602, 'Unknown tool: $name');
    final args = params['arguments'] is Map<String, dynamic>
        ? params['arguments'] as Map<String, dynamic>
        : <String, dynamic>{};
    try {
      final out = tool.run(args);
      return {
        'content': [
          {'type': 'text', 'text': jsonEncode(out)},
        ],
        'isError': false,
      };
    } on _ToolError catch (e) {
      return {
        'content': [
          {'type': 'text', 'text': e.message},
        ],
        'isError': true,
      };
    }
  }

  // ---- Tools --------------------------------------------------------------

  late final List<_Tool> _tools = [
    _Tool(
      'get_status',
      'Current timer, pomodoro and the shared description/project draft.',
      const {},
      (_) => _status(),
    ),
    _Tool(
      'start_timer',
      'Start tracking a new activity. Any active activity is stopped first. '
          'Without arguments the current description/project draft is used.',
      {
        'description': _str('What you are working on.'),
        'project': _str('Project name or id. Use an empty string for none.'),
      },
      (a) {
        final desc = _optString(a, 'description');
        final proj = _optString(a, 'project');
        if (desc == null && proj == null) {
          state.start();
        } else {
          state.start(
            description: desc ?? state.draftDescription,
            projectId: proj == null
                ? state.draftProjectId
                : (proj.isEmpty ? null : _project(proj).id),
          );
        }
        return _status();
      },
    ),
    _Tool('pause_timer', 'Pause the running activity.', const {}, (_) {
      if (!state.isRunning) throw _ToolError('No activity is running.');
      state.pause();
      return _status();
    }),
    _Tool('resume_timer', 'Resume the paused activity.', const {}, (_) {
      if (!state.isPaused) throw _ToolError('No activity is paused.');
      state.resume();
      return _status();
    }),
    _Tool('stop_timer', 'Stop the active activity.', const {}, (_) {
      if (state.current == null) throw _ToolError('No active activity.');
      state.stop();
      return _status();
    }),
    _Tool(
      'set_description',
      'Change the description and/or project of the active activity and the '
          'shared draft.',
      {
        'description': _str('New description.'),
        'project': _str('Project name or id. Use an empty string for none.'),
      },
      (a) {
        final desc = _optString(a, 'description');
        final proj = _optString(a, 'project');
        if (desc == null && proj == null) {
          throw _ToolError('Provide description and/or project.');
        }
        state.setDraft(
          description: desc,
          projectId: (proj == null || proj.isEmpty) ? null : _project(proj).id,
          clearProject: proj != null && proj.isEmpty,
        );
        return _status();
      },
    ),
    _Tool(
      'list_projects',
      'List projects with their total tracked time.',
      {
        'include_archived': {
          'type': 'boolean',
          'description': 'Include archived projects (default false).',
        },
      },
      (a) => [
        for (final p in state.projects)
          if (a['include_archived'] == true || !p.archived) _projectJson(p),
      ],
    ),
    _Tool(
      'create_project',
      'Create a project.',
      {
        'name': _str('Project name.'),
        'color': _str('Optional color as #RRGGBB.'),
      },
      (a) {
        final name = (_optString(a, 'name') ?? '').trim();
        if (name.isEmpty) throw _ToolError('name is required.');
        final clash = state.projects
            .where((p) => p.name.toLowerCase() == name.toLowerCase())
            .firstOrNull;
        if (clash != null) {
          throw _ToolError('A project named "${clash.name}" already exists.');
        }
        var color = kProjectColors.first.toARGB32();
        final c = _optString(a, 'color');
        if (c != null) {
          final m = RegExp(r'^#?([0-9a-fA-F]{6})$').firstMatch(c.trim());
          if (m == null) throw _ToolError('color must look like #RRGGBB.');
          color = 0xFF000000 | int.parse(m.group(1)!, radix: 16);
        }
        return _projectJson(state.addProject(name, color));
      },
    ),
    _Tool(
      'list_entries',
      'List tracked activities, newest first.',
      {
        'from': _str('Only entries ending on or after this ISO 8601 time/date.'),
        'to': _str('Only entries starting before this ISO 8601 time/date.'),
        'project': _str('Only entries of this project name or id.'),
        'limit': {
          'type': 'integer',
          'description': 'Maximum entries to return (default 50, max 500).',
        },
      },
      (a) {
        final from = _optDate(a, 'from');
        final to = _optDate(a, 'to');
        final proj = _optString(a, 'project');
        final projectId = (proj == null || proj.isEmpty) ? null : _project(proj).id;
        final limit = ((a['limit'] as num?)?.toInt() ?? 50).clamp(1, 500);
        final all = state.entries.where((e) {
          if (e.segments.isEmpty) return false;
          if (projectId != null && e.projectId != projectId) return false;
          if (from != null && e.endedAt.isBefore(from)) return false;
          if (to != null && !e.startedAt.isBefore(to)) return false;
          return true;
        }).toList()
          ..sort((x, y) => y.startedAt.compareTo(x.startedAt));
        return {
          'total_matching': all.length,
          'total_seconds':
              all.fold<int>(0, (sum, e) => sum + e.total.inSeconds),
          'entries': all.take(limit).map(_entryJson).toList(),
        };
      },
    ),
    _Tool(
      'pomodoro',
      'Control the pomodoro timer.',
      {
        'action': {
          'type': 'string',
          'enum': ['start', 'pause', 'reset', 'skip'],
          'description': 'start also resumes a paused phase.',
        },
      },
      (a) {
        switch (a['action']) {
          case 'start':
            state.pomoStart();
          case 'pause':
            state.pomoPause();
          case 'reset':
            state.pomoReset();
          case 'skip':
            state.pomoSkip();
          default:
            throw _ToolError('action must be start, pause, reset or skip.');
        }
        return _status();
      },
      required: const ['action'],
    ),
  ];

  // ---- Helpers ------------------------------------------------------------

  static Map<String, Object?> _str(String description) =>
      {'type': 'string', 'description': description};

  static String? _optString(Map<String, dynamic> a, String key) {
    final v = a[key];
    if (v == null) return null;
    if (v is! String) throw _ToolError('$key must be a string.');
    return v;
  }

  static DateTime? _optDate(Map<String, dynamic> a, String key) {
    final v = _optString(a, key);
    if (v == null || v.isEmpty) return null;
    final d = DateTime.tryParse(v);
    if (d == null) throw _ToolError('$key must be an ISO 8601 date or time.');
    return d;
  }

  Project _project(String nameOrId) {
    for (final p in state.projects) {
      if (p.id == nameOrId) return p;
    }
    final matches = state.projects
        .where((p) => p.name.toLowerCase() == nameOrId.trim().toLowerCase())
        .toList();
    if (matches.isEmpty) throw _ToolError('No project "$nameOrId".');
    if (matches.length > 1) {
      throw _ToolError('Several projects are named "$nameOrId"; use the id.');
    }
    return matches.first;
  }

  Map<String, Object?> _projectJson(Project p) => {
        'id': p.id,
        'name': p.name,
        'color': '#${(p.colorValue & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}',
        'archived': p.archived,
        'total_seconds': state.projectTotal(p.id).inSeconds,
      };

  Map<String, Object?> _entryJson(Entry e) => {
        'id': e.id,
        'description': e.description,
        'project': state.projectById(e.projectId)?.name,
        'project_id': e.projectId,
        'kind': e.kind.name,
        'status': e.status.name,
        'started_at': e.startedAt.toIso8601String(),
        'ended_at': e.status == EntryStatus.stopped
            ? e.endedAt.toIso8601String()
            : null,
        'seconds': e.total.inSeconds,
      };

  Map<String, Object?> _status() {
    final cur = state.current;
    return {
      'timer': cur == null ? null : _entryJson(cur),
      'pomodoro': {
        'phase': state.pomoPhase.name,
        'running': state.pomoRunning,
        'active': state.pomoActive,
        'remaining_seconds': state.pomoRemaining.inSeconds,
        'completed_sessions': state.pomoCompleted,
      },
      'draft': {
        'description': state.draftDescription,
        'project': state.projectById(state.draftProjectId)?.name,
      },
    };
  }
}

enum McpStatus { stopped, running, failed }

class _Tool {
  _Tool(this.name, this.description, this.properties, this.run,
      {this.required = const []});

  final String name;
  final String description;
  final Map<String, Object?> properties;
  final List<String> required;
  final Object? Function(Map<String, dynamic> args) run;

  Map<String, Object?> describe() => {
        'name': name,
        'description': description,
        'inputSchema': {
          'type': 'object',
          'properties': properties,
          if (required.isNotEmpty) 'required': required,
        },
      };
}

class _ToolError implements Exception {
  _ToolError(this.message);
  final String message;
}

class _RpcError implements Exception {
  _RpcError(this.code, this.message);
  final int code;
  final String message;
}
