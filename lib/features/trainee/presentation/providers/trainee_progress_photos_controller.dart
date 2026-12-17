import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gym_genie/core/auth/session_cleanup.dart';
import 'package:gym_genie/features/trainee/data/trainee_progress_photos_repository.dart';
import 'package:gym_genie/features/trainee/domain/progress_photo_models.dart';

/// Optional test hook for rendering progress photo images from in-memory bytes
/// without network requests.
typedef ProgressPhotoImageProviderBuilder = ImageProvider Function(
  String signedUrl,
  String cacheKey,
);

final progressPhotoImageProviderOverrideProvider =
    Provider<ProgressPhotoImageProviderBuilder?>((_) => null);

/// Immutable UI state for the trainee Progress Photos feature.
@immutable
class TraineeProgressPhotosState {
  const TraineeProgressPhotosState({
    required this.isConfigured,
    this.isLoading = false,
    this.isUploading = false,
    this.snapshot = TraineeProgressPhotosSnapshot.empty,
    this.loadError,
    this.uploadError,
    this.uploadSucceeded = false,
    this.pendingRetryImage,
  });

  final bool isConfigured;
  final bool isLoading;
  final bool isUploading;
  final TraineeProgressPhotosSnapshot snapshot;
  final Object? loadError;
  final Object? uploadError;
  final bool uploadSucceeded;
  final PickedProgressImage? pendingRetryImage;

  TraineeProgressPhotosState copyWith({
    bool? isConfigured,
    bool? isLoading,
    bool? isUploading,
    TraineeProgressPhotosSnapshot? snapshot,
    Object? loadError = _sentinel,
    Object? uploadError = _sentinel,
    bool? uploadSucceeded,
    Object? pendingRetryImage = _sentinel,
  }) {
    return TraineeProgressPhotosState(
      isConfigured: isConfigured ?? this.isConfigured,
      isLoading: isLoading ?? this.isLoading,
      isUploading: isUploading ?? this.isUploading,
      snapshot: snapshot ?? this.snapshot,
      loadError: loadError == _sentinel ? this.loadError : loadError,
      uploadError: uploadError == _sentinel ? this.uploadError : uploadError,
      uploadSucceeded: uploadSucceeded ?? this.uploadSucceeded,
      pendingRetryImage: pendingRetryImage == _sentinel
          ? this.pendingRetryImage
          : pendingRetryImage as PickedProgressImage?,
    );
  }
}

const Object _sentinel = Object();

/// Manages loading, uploading, rollback-safe retry, and monthly reminder state
/// for the trainee's rolling 2-slot progress photos.
class TraineeProgressPhotosController
    extends StateNotifier<TraineeProgressPhotosState> {
  TraineeProgressPhotosController(this._repository)
      : super(
          TraineeProgressPhotosState(
            isConfigured: _repository.isConfigured,
            isLoading: _repository.isConfigured,
          ),
        ) {
    if (_repository.isConfigured) {
      load();
    }
  }

  final TraineeProgressPhotosRepository _repository;

  Future<void> load({bool silent = false}) async {
    if (!_repository.isConfigured) {
      if (!mounted) return;
      state = const TraineeProgressPhotosState(isConfigured: false);
      return;
    }

    if (!silent) {
      state = state.copyWith(isLoading: true, loadError: null);
    }

    try {
      final snapshot = await _repository.loadPhotos();
      if (!mounted) return;
      state = state.copyWith(
        isLoading: false,
        snapshot: snapshot,
        loadError: null,
      );
    } catch (error) {
      if (!mounted) return;
      state = state.copyWith(
        isLoading: false,
        loadError: error,
      );
    }
  }

  Future<void> uploadPickedImage(PickedProgressImage image) async {
    if (state.isUploading) return;
    state = state.copyWith(
      isUploading: true,
      uploadError: null,
      uploadSucceeded: false,
      pendingRetryImage: image,
    );

    try {
      final updated = await _repository.uploadPhoto(image);
      if (!mounted) return;
      state = state.copyWith(
        isUploading: false,
        snapshot: updated,
        loadError: null,
        uploadError: null,
        uploadSucceeded: true,
        pendingRetryImage: null,
      );
    } catch (error) {
      if (!mounted) return;
      state = state.copyWith(
        isUploading: false,
        uploadError: error,
        uploadSucceeded: false,
        pendingRetryImage: image,
      );
    }
  }

  Future<void> retryUpload() async {
    final pending = state.pendingRetryImage;
    if (pending == null || state.isUploading) return;
    await uploadPickedImage(pending);
  }

  void dismissFeedback() {
    state = state.copyWith(
      uploadError: null,
      uploadSucceeded: false,
    );
  }
}

final traineeProgressPhotosControllerProvider = StateNotifierProvider
    .autoDispose<TraineeProgressPhotosController, TraineeProgressPhotosState>(
  (ref) {
    // Re-create with a fresh empty state whenever the active user changes.
    watchSessionUserId(ref);
    final repository = ref.watch(traineeProgressPhotosRepositoryProvider);
    return TraineeProgressPhotosController(repository);
  },
);
