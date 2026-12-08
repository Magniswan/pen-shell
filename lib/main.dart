import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:characters/characters.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'pinyin.dart';

const app = String.fromEnvironment('PEN_APP', defaultValue: 'home');
const standalone = bool.fromEnvironment('PEN_STANDALONE');
const paper = Color(0xfff1f6fb);
const ink = Color(0xff132b43);
const accent = Color(0xff166964);
const titles = {'notes': '便签', 'dictionary': '词条'};

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final lexicon = app == 'home' && !standalone
      ? null
      : PinyinLexicon(await rootBundle.loadString('assets/pinyin.tsv'));
  if (Platform.environment['PEN_SELF_TEST'] == '1' && lexicon != null) {
    final editing = InputState(lexicon);
    editing.controller.text = 'A尾';
    editing.controller.selection = const TextSelection.collapsed(offset: 1);
    for (final key in 'nihao'.split('')) {
      editing.type(key);
    }
    if (editing.controller.text != 'Anihao尾' ||
        !editing.controller.value.composing.isValid ||
        !editing.candidates.contains('你好')) {
      throw StateError('Composing text did not appear at the cursor');
    }
    editing.commit('你好');
    if (editing.controller.text != 'A你好尾' ||
        editing.controller.value.composing.isValid) {
      throw StateError('Candidate was not committed at the cursor');
    }
    editing.dispose();
    stdout.writeln('PEN_INPUT_SELF_TEST_OK $app');
  }
  runApp(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      fontFamily: 'NotoPen',
      colorScheme: ColorScheme.fromSeed(seedColor: accent),
      scaffoldBackgroundColor: paper,
    ),
    home: PenScreen(lexicon),
  ));
}

Future<List<String>> shell(String action) async {
  final path = Platform.environment['PEN_SHELL_SOCKET'];
  if (path == null) throw StateError('没有连接桌面');
  final socket = await Socket.connect(
    InternetAddress(path, type: InternetAddressType.unix),
    0,
    timeout: const Duration(seconds: 2),
  );
  try {
    socket.writeln(action);
    await socket.flush();
    final response = await utf8.decoder
        .bind(socket).transform(const LineSplitter()).first
        .timeout(const Duration(seconds: 6));
    final reply = jsonDecode(response) as Map<String, dynamic>;
    if (reply['error'] != null) throw StateError('${reply['error']}');
    return List<String>.from(reply['apps'] as List);
  } finally {
    socket.destroy();
  }
}

class InputState extends ChangeNotifier {
  InputState(this.lexicon) {
    controller.addListener(_externalEdit);
  }

  final PinyinLexicon lexicon;
  final controller = TextEditingController();
  String pending = '';
  TextRange _span = TextRange.empty;
  bool chinese = true;
  bool symbols = false;
  bool _writing = false;

  List<String> get candidates => lexicon.candidates(pending);

  TextRange get _selection {
    final value = controller.value;
    final selected = value.selection;
    if (!selected.isValid || selected.end > value.text.length) {
      return TextRange.collapsed(value.text.length);
    }
    return TextRange(start: selected.start, end: selected.end);
  }

  void _externalEdit() {
    if (_writing || pending.isEmpty) return;
    pending = '';
    _span = TextRange.empty;
    notifyListeners();
  }

  void _replace(TextRange span, String value, {bool compose = false}) {
    final text = controller.text.replaceRange(span.start, span.end, value);
    final end = span.start + value.length;
    _span = compose ? TextRange(start: span.start, end: end) : TextRange.empty;
    _writing = true;
    try {
      controller.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: end),
        composing: _span,
      );
    } finally {
      _writing = false;
    }
    notifyListeners();
  }

  void type(String key) {
    if (chinese && !symbols && RegExp(r'^[a-z]$').hasMatch(key)) {
      if (pending.length >= 32) return;
      final span = pending.isEmpty ? _selection : _span;
      pending += key;
      _replace(span, pending, compose: true);
      return;
    }
    if (pending.isNotEmpty) commit(candidates.firstOrNull ?? pending);
    _replace(_selection, key);
  }

  void commit(String value) {
    if (pending.isEmpty) return;
    final span = _span;
    pending = '';
    _replace(span, value);
  }

  void backspace() {
    if (pending.isNotEmpty) {
      final span = _span;
      pending = pending.substring(0, pending.length - 1);
      _replace(span, pending, compose: pending.isNotEmpty);
      return;
    }
    final span = _selection;
    if (!span.isCollapsed) {
      _replace(span, '');
    } else if (span.start > 0) {
      final before = controller.text.substring(0, span.start);
      final width = before.characters.last.length;
      _replace(TextRange(start: span.start - width, end: span.start), '');
    }
  }

  void toggleLanguage() {
    if (pending.isNotEmpty) commit(pending);
    chinese = !chinese;
    symbols = false;
    notifyListeners();
  }

  void toggleSymbols() {
    if (pending.isNotEmpty) commit(pending);
    symbols = !symbols;
    notifyListeners();
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }
}

class PenScreen extends StatefulWidget {
  const PenScreen(this.lexicon, {super.key});
  final PinyinLexicon? lexicon;

  @override
  State<PenScreen> createState() => _PenScreenState();
}

class _PenScreenState extends State<PenScreen> {
  final notesPath = Platform.environment['PEN_NOTES_FILE'];
  Timer? noteSave;
  InputState? notesEditor;
  bool get managedNotes => app == 'notes' && notesPath != null;
  String route = app;
  final editors = <String, InputState>{};
  InputState? get input => widget.lexicon == null || route == 'home'
      ? null
      : editors.putIfAbsent(route, () => InputState(widget.lexicon!));
  bool typing = false;
  bool docked = false;
  Offset? keyboardPosition;
  Offset? edgeStart;
  Offset? bottomStart;
  DateTime? bottomTime;
  List<String> recent = [];
  bool showRecent = false;
  String? commandError;

  @override
  void initState() {
    super.initState();
    if (!managedNotes) return;
    notesEditor = input;
    final file = File(notesPath!);
    try {
      if (file.existsSync()) notesEditor!.controller.text = file.readAsStringSync();
    } on FileSystemException {
      commandError = '读取便签失败';
    }
    notesEditor!.controller.addListener(scheduleNoteSave);
  }

  void scheduleNoteSave() {
    noteSave?.cancel();
    noteSave = Timer(const Duration(milliseconds: 350), saveNote);
  }

  void saveNote() {
    if (notesEditor == null) return;
    final file = File(notesPath!);
    try {
      final pending = notesEditor!.controller.value.composing;
      var text = notesEditor!.controller.text;
      if (pending.isValid) text = text.replaceRange(pending.start, pending.end, '');
      final temporary = File('${file.path}.$pid.tmp');
      temporary.writeAsStringSync(text, flush: true);
      temporary.renameSync(file.path);
    } on FileSystemException {
      if (mounted && commandError != '保存便签失败') {
        setState(() => commandError = '保存便签失败');
      }
    }
  }

  Future<void> navigate(String target) async {
    if (standalone) {
      setState(() {
        showRecent = target == 'recent';
        if (target == 'home' || titles.containsKey(target)) {
          if (input?.pending.isNotEmpty ?? false) input!.commit(input!.pending);
          route = target;
          typing = false;
        }
        if (titles.containsKey(target)) {
          recent = [target, ...recent.where((id) => id != target)];
        }
      });
      return;
    }
    try {
      final apps = await shell(target);
      if (!mounted) return;
      setState(() {
        commandError = null;
        recent = apps;
        showRecent = target == 'recent';
      });
    } catch (_) {
      if (mounted) setState(() => commandError = '桌面连接失败');
    }
  }

  void back() {
    if (typing || showRecent) {
      if (input?.pending.isNotEmpty ?? false) input!.commit(input!.pending);
      setState(() {
        typing = false;
        showRecent = false;
      });
    } else if (!managedNotes && route != 'home') {
      navigate('home');
    }
  }

  @override
  void dispose() {
    noteSave?.cancel();
    notesEditor?.controller.removeListener(scheduleNoteSave);
    for (final editor in editors.values) {
      editor.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(body: LayoutBuilder(builder: (context, constraints) {
      final w = constraints.maxWidth;
      final h = constraints.maxHeight;
      final panelWidth = docked ? w : math.min(w - 16, 528.0);
      final keyHeight = (h * .103).clamp(22.0, 32.0);
      final panelHeight = keyHeight * 4 + 52;
      final maxX = math.max(0.0, w - panelWidth);
      final maxY = math.max(0.0, h - panelHeight - 27);
      final position = docked
          ? Offset(0, maxY)
          : keyboardPosition ?? Offset((w - panelWidth) / 2, maxY - 4);
      final clamped = Offset(position.dx.clamp(0.0, maxX), position.dy.clamp(0.0, maxY));
      return Listener(
        onPointerDown: (event) {
          final x = event.localPosition.dx;
          edgeStart = x <= 16 || x >= w - 16 ? event.localPosition : null;
        },
        onPointerUp: (event) {
          final start = edgeStart;
          edgeStart = null;
          if (start == null) return;
          final delta = event.localPosition - start;
          final inward = start.dx <= 16 ? delta.dx : -delta.dx;
          if (inward > 42 && delta.dy.abs() < 36) back();
        },
        child: Stack(children: [
          Positioned.fill(
            bottom: 25,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 3),
                child: Row(children: [
                  Text(route == 'home' ? '主屏' : titles[route]!,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: ink)),
                  if (commandError != null)
                    Padding(padding: const EdgeInsets.only(left: 14), child: Text(commandError!)),
                ]),
              ),
              if (route == 'home')
                Expanded(child: centerApps())
              else
                Expanded(child: editor()),
            ]),
          ),
          if (typing && input != null)
            Positioned(
              left: clamped.dx,
              top: clamped.dy,
              width: panelWidth,
              child: keyboard(
                keyHeight,
                onDrag: (delta) => setState(() {
                  docked = false;
                  keyboardPosition = clamped + delta;
                }),
              ),
            ),
          Positioned(
            bottom: 0, left: 0, right: 0, height: 25,
            child: ColoredBox(
              color: const Color(0xffdae6ef),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                if (route != 'home') navButton('返回', back),
                if (managedNotes)
                  navButton('保存并关闭', () {
                    if (input!.pending.isNotEmpty) input!.commit(input!.pending);
                    saveNote();
                    if (commandError != '保存便签失败') exit(0);
                  }),
                if (!managedNotes) ...[
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onVerticalDragStart: (details) {
                    bottomStart = details.globalPosition;
                    bottomTime = DateTime.now();
                  },
                  onVerticalDragUpdate: (details) {
                    final start = bottomStart;
                    if (start == null || start.dy - details.globalPosition.dy < 24) return;
                    bottomStart = null;
                    final long = DateTime.now().difference(bottomTime!).inMilliseconds > 320;
                    navigate(long ? 'recent' : 'home');
                  },
                  child: navButton('主屏', () => navigate('home')),
                ),
                navButton('最近任务', () => navigate('recent')),
                ],
              ]),
            ),
          ),
          if (showRecent)
            Positioned.fill(bottom: 25, child: ColoredBox(
              color: paper,
              child: Column(children: [
                Row(children: [
                  TextButton(onPressed: back, child: const Text('返回')),
                  const Text('最近任务', style: TextStyle(fontWeight: FontWeight.w700)),
                ]),
                Expanded(child: centerApps(only: recent)),
              ]),
            )),
        ]),
      );
    }));
  }

  Widget navButton(String label, VoidCallback callback) => TextButton(
    onPressed: callback,
    style: TextButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      minimumSize: const Size(0, 24),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      textStyle: const TextStyle(fontFamily: 'NotoPen', fontSize: 12),
    ),
    child: Text(label),
  );

  Widget centerApps({List<String>? only}) {
    final apps = only?.where(titles.containsKey).toList() ?? titles.keys.toList();
    if (apps.isEmpty) return const Center(child: Text('暂无最近应用'));
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      alignment: WrapAlignment.center,
      spacing: 12,
      runSpacing: 8,
      children: [
        for (final id in apps)
          SizedBox(
            width: 138,
            height: 74,
            child: OutlinedButton.icon(
              onPressed: () => navigate(id),
              icon: Icon(id == 'notes' ? Icons.edit_note : Icons.menu_book_outlined),
              label: Text(titles[id]!),
            ),
          ),
      ],
    );
  }

  Widget editor() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(
        key: ValueKey(route),
        controller: input!.controller,
        readOnly: true,
        showCursor: true,
        onTap: () => setState(() => typing = true),
        decoration: InputDecoration(
          isDense: true,
          filled: true,
          fillColor: Colors.white,
          border: const OutlineInputBorder(),
          hintText: route == 'notes' ? '点这里写便签' : '点这里输入词语',
        ),
      ),
      if (route == 'dictionary')
        ListenableBuilder(
          listenable: input!.controller,
          builder: (context, _) {
            final value = input!.controller.text;
            final entry = const {
              '你好': 'hello',
              '中国': 'China',
              '输入法': 'input method',
              '词典': 'dictionary',
            }[value];
            return Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(entry ?? (value.isEmpty ? '本地词条示例' : '示例词库里没有这条')),
            );
          },
        ),
    ]),
  );

  Widget keyboard(double height, {required ValueChanged<Offset> onDrag}) {
    final state = input!;
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final rows = state.symbols
            ? ['1234567890', '@#%+-=/*', '，。！？:;']
            : ['qwertyuiop', 'asdfghjkl', 'zxcvbnm'];
        final candidates = state.candidates;
        return Material(
          color: const Color(0xffdce9ef),
          elevation: 5,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 3, 6, 5),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(height: 20, child: Row(children: [
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onPanUpdate: (event) => onDrag(event.delta),
                    child: const Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(
                        padding: EdgeInsets.only(left: 8),
                        child: Icon(Icons.drag_handle, size: 17, color: ink),
                      ),
                    ),
                  ),
                ),
                navButton(docked ? '悬浮' : '停靠', () => setState(() => docked = !docked)),
                navButton('收起', back),
              ])),
              SizedBox(
                height: 22,
                child: candidates.isEmpty
                    ? Align(alignment: Alignment.centerLeft, child: Text(state.pending))
                    : ListView(scrollDirection: Axis.horizontal, children: [
                        for (final candidate in candidates)
                          navButton(candidate, () => state.commit(candidate)),
                      ]),
              ),
              for (final row in rows)
                Row(children: [
                  for (final letter in row.characters)
                    keyButton(letter, height, () => state.type(letter)),
                ]),
              Row(children: [
                keyButton(state.chinese ? '中' : '英', height, state.toggleLanguage),
                keyButton(state.symbols ? 'ABC' : '123', height, state.toggleSymbols),
                keyButton('空格', height, () {
                  if (state.pending.isEmpty) {
                    state.type(' ');
                  } else {
                    state.commit(state.candidates.firstOrNull ?? state.pending);
                  }
                }, flex: 3),
                keyButton('退格', height, state.backspace),
              ]),
            ]),
          ),
        );
      },
    );
  }

  Widget keyButton(String label, double height, VoidCallback pressed, {int flex = 1}) =>
      Expanded(
        flex: flex,
        child: Padding(
          padding: const EdgeInsets.all(1),
          child: SizedBox(
            height: height - 2,
            child: Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(5),
              child: InkWell(
                borderRadius: BorderRadius.circular(5),
                onTap: pressed,
                child: Center(child: Text(label, style: const TextStyle(fontFamily: 'NotoPen', color: ink))),
              ),
            ),
          ),
        ),
      );
}
