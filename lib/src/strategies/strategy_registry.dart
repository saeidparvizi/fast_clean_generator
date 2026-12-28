import '../blueprint/stack_config.dart';
import '../exceptions/generator_exception.dart';
import 'bloc/bloc_state_strategy.dart';
import 'getx/getx_router_strategy.dart';
import 'getx/getx_state_strategy.dart';
import 'http_strategy.dart';
import 'router_strategy.dart';
import 'shared/go_router_strategy.dart';
import 'shared/http_strategies.dart';
import 'state_strategy.dart';

/// Bundle of resolved strategies matching a [StackConfig].
class ResolvedStrategies {
  /// Strategy responsible for state management, DI, pages, and AI guidance.
  final StateManagementStrategy state;

  /// Strategy responsible for routing files and navigation wiring.
  final RouterStrategy router;

  /// Strategy responsible for HTTP client setup and remote data sources.
  final HttpStrategy http;

  /// Creates a [ResolvedStrategies] bundle.
  const ResolvedStrategies({
    required this.state,
    required this.router,
    required this.http,
  });

  /// Aggregates all required runtime dependencies across state, router, and
  /// HTTP strategies (plus Clean Architecture base packages).
  Map<String, String> collectRequiredDependencies() => <String, String>{
        ...state.requiredDependencies,
        ...router.requiredDependencies,
        'dartz': '^0.10.1',
        'equatable': '^2.0.5',
        ...http.requiredDependencies,
      };
}

/// Central registry resolving concrete strategies from a [StackConfig].
class StrategyRegistry {
  /// Creates a [StrategyRegistry].
  const StrategyRegistry();

  /// Resolves the strategy bundle for [stack].
  ResolvedStrategies resolve(StackConfig stack) {
    stack.validated();
    return ResolvedStrategies(
      state: resolveState(stack.state),
      router: resolveRouter(stack.router),
      http: resolveHttp(stack.http),
    );
  }

  /// Resolves a [StateManagementStrategy] for [type].
  StateManagementStrategy resolveState(StateType type) {
    switch (type) {
      case StateType.getx:
        return const GetxStateStrategy();
      case StateType.bloc:
        return const BlocStateStrategy();
      case StateType.riverpod:
        throw GenerationException(
          'State strategy "${type.wireName}" is not registered yet.',
        );
    }
  }

  /// Resolves a [RouterStrategy] for [type].
  RouterStrategy resolveRouter(RouterType type) {
    switch (type) {
      case RouterType.getx:
        return const GetxRouterStrategy();
      case RouterType.goRouter:
        return const GoRouterStrategy();
    }
  }

  /// Resolves an [HttpStrategy] for [type].
  HttpStrategy resolveHttp(HttpClientType type) {
    switch (type) {
      case HttpClientType.getConnect:
        return const GetConnectHttpStrategy();
      case HttpClientType.dio:
        return const DioHttpStrategy();
    }
  }
}
