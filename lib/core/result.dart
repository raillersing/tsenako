/// Résultat d'une opération métier.
/// Le repository et les controllers utilisent [AppResult] au lieu d'exceptions
/// pour les erreurs métier prévisibles.
sealed class AppResult<T, E> {
  const AppResult();

  bool get isSuccess => this is Success<T, E>;
  bool get isFailure => this is Failure<T, E>;

  T? get value => switch (this) {
    Success<T, E>(value: final v) => v,
    _ => null,
  };

  E? get error => switch (this) {
    Failure<T, E>(error: final e) => e,
    _ => null,
  };

  R when<R>({
    required R Function(T value) success,
    required R Function(E error) failure,
  }) => switch (this) {
    Success<T, E>(value: final v) => success(v),
    Failure<T, E>(error: final e) => failure(e),
  };
}

final class Success<T, E> extends AppResult<T, E> {
  const Success(this.value);

  @override
  final T value;
}

final class Failure<T, E> extends AppResult<T, E> {
  const Failure(this.error);

  @override
  final E error;
}
