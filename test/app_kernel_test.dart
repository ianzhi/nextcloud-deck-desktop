// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:app_kernel/app_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

/// 内核本身的行为：解析、覆盖、生命周期、错误。
/// 这个包不依赖 Flutter，这里借 flutter_test 跑，方便一并回归。
void main() {
  group('ServiceContainer', () {
    test('单例懒创建，只建一次', () {
      var created = 0;
      final container = ServiceContainer();
      container.register<String>((_) {
        created++;
        return 'value';
      });

      expect(created, 0); // 只注册不该触发构造
      expect(container.get<String>(), 'value');
      expect(container.get<String>(), 'value');
      expect(created, 1);
    });

    test('registerFactory 每次解析都新建', () {
      var created = 0;
      final container = ServiceContainer()..registerFactory<int>((_) => ++created);

      expect(container.get<int>(), 1);
      expect(container.get<int>(), 2);
    });

    test('registerInstance 直接返回同一个对象', () {
      final instance = StringBuffer('x');
      final container = ServiceContainer()..registerInstance(instance);
      expect(identical(container.get<StringBuffer>(), instance), isTrue);
    });

    test('后注册的覆盖先注册的，方便测试替身与插件换实现', () {
      final container = ServiceContainer()
        ..register<num>((_) => 1)
        ..register<num>((_) => 2);

      expect(container.get<num>(), 2);
    });

    test('tag 区分同一类型的多个实现', () {
      final container = ServiceContainer()
        ..register<String>((_) => 'a', tag: 'primary')
        ..register<String>((_) => 'b', tag: 'backup');

      expect(container.get<String>(tag: 'primary'), 'a');
      expect(container.get<String>(tag: 'backup'), 'b');
      expect(container.isRegistered<String>(), isFalse);
      expect(container.tryGet<String>(), isNull);
    });

    test('取不到时抛 ServiceNotRegistered，并带上解析路径', () {
      final container = ServiceContainer()..register<Uri>((c) => Uri.parse(c.get<String>()));
      expect(
        () => container.get<Uri>(),
        throwsA(isA<ServiceNotRegistered>()
            .having((e) => e.type, 'type', 'String')
            .having((e) => e.path, 'path', contains('Uri'))),
      );
    });

    test('循环依赖直接报错，而不是栈溢出', () {
      final container = ServiceContainer();
      container.register<String>((c) => c.get<int>().toString());
      container.register<int>((c) => c.get<String>().length);

      expect(() => container.get<String>(), throwsA(isA<CircularDependency>()));
    });

    test('子容器取不到会问父容器，自己注册了就用自己的', () {
      final parent = ServiceContainer(name: 'parent')..register<String>((_) => 'parent');
      final child = ServiceContainer(parent: parent, name: 'child');

      expect(child.get<String>(), 'parent');
      child.register<String>((_) => 'child');
      expect(child.get<String>(), 'child');
      expect(parent.get<String>(), 'parent');
    });

    test('释放顺序与创建顺序相反，KernelService 自动跟着释放', () async {
      final log = <String>[];
      final container = ServiceContainer()
        ..register<First>((_) => First(log))
        ..register<Second>((_) => Second(log));

      container.get<First>();
      container.get<Second>();
      await container.dispose();

      // 后创建的先释放。
      expect(log, ['second', 'first']);
      expect(container.isDisposed, isTrue);
    });

    test('onDispose 回调可以替代实现接口', () async {
      final log = <String>[];
      final container = ServiceContainer()
        ..register<String>((_) => 'x', onDispose: (value) => log.add(value));

      container.get<String>();
      await container.dispose();
      expect(log, ['x']);
    });

    test('释放后再取服务会抛错，重复释放是幂等的', () async {
      final container = ServiceContainer()..register<String>((_) => 'x');
      await container.dispose();
      await container.dispose();
      expect(() => container.get<String>(), throwsA(isA<ServiceContainerDisposed>()));
    });
  });

  group('AppKernel', () {
    test('按 dependencies 排序 register 与 boot，不依赖声明顺序', () async {
      final log = <String>[];
      // C 依赖 A：即使 C 写在最前面，也必须等 A 注册/启动之后。
      final kernel = AppKernel(providers: [
        _ProviderC(log),
        _ProviderB(log),
        _ProviderA(log),
      ]);

      expect(log, ['register:a', 'register:c', 'register:b']);

      await kernel.boot();
      expect(log.where((line) => line.startsWith('boot:')), ['boot:a', 'boot:c', 'boot:b']);
    });

    test('boot 只跑一次', () async {
      final log = <String>[];
      final kernel = AppKernel(providers: [_ProviderA(log)]);
      await kernel.boot();
      await kernel.boot();
      expect(log.where((line) => line.startsWith('boot:')), hasLength(1));
      expect(kernel.isBooted, isTrue);
    });

    test('启动后再加 provider 会被拒绝', () async {
      final kernel = AppKernel();
      await kernel.boot();
      expect(() => kernel.add(_ProviderA([])), throwsStateError);
    });

    test('释放时逆序 shutdown，并把容器里的服务一起释放', () async {
      final log = <String>[];
      final kernel =
          AppKernel(providers: [_ProviderA(log), _ProviderB(log), _PluginProbe(log)]);
      await kernel.boot();
      kernel.services.get<String>(tag: 'a');
      await kernel.dispose();

      expect(log, [
        'register:a',
        'register:b',
        'register:probe',
        'boot:a',
        'boot:b',
        'boot:probe',
        'shutdown:probe',
        'shutdown:b',
        'shutdown:a',
      ]);
      expect(kernel.services.isDisposed, isTrue);
    });

    test('provider 之间依赖成环会报错', () {
      expect(
        () => AppKernel(providers: [_CycleA(), _CycleB()]),
        throwsStateError,
      );
    });

    test('没挂上的依赖被当成可选能力，不阻塞启动', () async {
      final kernel = AppKernel(providers: [_ProviderB([])]);
      await kernel.boot();
      expect(kernel.isBooted, isTrue);
    });
  });
}

/// 观察 register / boot / shutdown 顺序的最小 provider。
abstract class _Provider extends ServiceProvider {
  _Provider(this.log);

  final List<String> log;

  String get label;

  @override
  String get name => label;

  @override
  void register(ServiceContainer container) {
    log.add('register:$label');
    container.register<String>((_) => label, tag: label);
  }

  @override
  Future<void> boot(ServiceContainer container) async => log.add('boot:$label');

  @override
  Future<void> shutdown(ServiceContainer container) async => log.add('shutdown:$label');
}

class _ProviderA extends _Provider {
  _ProviderA(super.log);

  @override
  String get label => 'a';
}

class _ProviderB extends _Provider {
  _ProviderB(super.log);

  @override
  String get label => 'b';

  // 依赖一个没挂上的类型：按「可选能力」处理，不应报错。
  @override
  List<Type> get dependencies => [_Ghost];
}

class _ProviderC extends _Provider {
  _ProviderC(super.log);

  @override
  String get label => 'c';

  @override
  List<Type> get dependencies => [_ProviderA];
}

class _PluginProbe extends _Provider {
  _PluginProbe(super.log);

  @override
  String get label => 'probe';
}

class _Ghost {}

class _CycleA extends ServiceProvider {
  @override
  List<Type> get dependencies => [_CycleB];

  @override
  void register(ServiceContainer container) {}
}

class _CycleB extends ServiceProvider {
  @override
  List<Type> get dependencies => [_CycleA];

  @override
  void register(ServiceContainer container) {}
}

class First implements KernelService {
  First(this.log);

  final List<String> log;

  @override
  Future<void> onDispose() async => log.add('first');
}

class Second implements KernelService {
  Second(this.log);

  final List<String> log;

  @override
  Future<void> onDispose() async => log.add('second');
}
