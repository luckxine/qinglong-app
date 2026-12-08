import 'package:flutter_test/flutter_test.dart';
import 'package:qinglong_app/module/task/task_script_parser.dart';

void main() {
  group('resolveTaskScript', () {
    test('根目录脚本只保留文件名', () {
      final TaskScriptRef? ref = resolveTaskScript('task x.py');
      expect(ref, isNotNull);
      expect(ref!.title, 'x.py');
      expect(ref.path, '');
    });

    test('多级目录拆分出父目录与文件名', () {
      final TaskScriptRef? ref = resolveTaskScript('task a/b/c.py');
      expect(ref, isNotNull);
      expect(ref!.title, 'c.py');
      expect(ref.path, 'a/b');
    });

    test('剥离脚本后的参数', () {
      final TaskScriptRef? ref = resolveTaskScript('task a.js --arg 1');
      expect(ref, isNotNull);
      expect(ref!.title, 'a.js');
      expect(ref.path, '');
    });

    test('制表符分隔可识别', () {
      final TaskScriptRef? ref = resolveTaskScript('task\tx.py');
      expect(ref, isNotNull);
      expect(ref!.title, 'x.py');
      expect(ref.path, '');
    });

    test('多个空格分隔可识别', () {
      final TaskScriptRef? ref = resolveTaskScript('task  x.py');
      expect(ref, isNotNull);
      expect(ref!.title, 'x.py');
      expect(ref.path, '');
    });

    test('只取第一个 token，文件名里的 task 不受影响', () {
      final TaskScriptRef? ref = resolveTaskScript('task task runner.py');
      expect(ref, isNotNull);
      expect(ref!.title, 'task');
      expect(ref.path, '');
    });

    test('空命令返回 null', () {
      expect(resolveTaskScript('task '), isNull);
    });

    test('非 task 命令返回 null', () {
      expect(resolveTaskScript('ql repo x'), isNull);
    });

    test('绝对路径返回 null', () {
      expect(resolveTaskScript('task /abs.py'), isNull);
    });

    test('包含上级目录返回 null', () {
      expect(resolveTaskScript('task ../x.py'), isNull);
    });

    test('null 命令返回 null', () {
      expect(resolveTaskScript(null), isNull);
    });
  });
}
