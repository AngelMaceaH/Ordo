import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/features/auth/data/supabase_auth_repository.dart';
import 'package:ordo/features/auth/domain/auth_repository.dart';
import 'package:ordo/features/auth/domain/session_status.dart';
import 'package:ordo/features/profile/data/supabase_profile_repository.dart';
import 'package:ordo/features/profile/domain/profile.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show Supabase, SupabaseClient;

final supabaseClientProvider = Provider<SupabaseClient>(
  (ref) => Supabase.instance.client,
);

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => SupabaseAuthRepository(ref.watch(supabaseClientProvider).auth),
);

final profileRepositoryProvider = Provider<ProfileRepository>(
  (ref) => SupabaseProfileRepository(ref.watch(supabaseClientProvider)),
);

final authUserProvider = StreamProvider<AuthUser?>(
  (ref) => ref.watch(authRepositoryProvider).watchUser(),
);

/// Profile of the signed-in user, or `null` when signed out.
final profileProvider = FutureProvider<Profile?>((ref) async {
  final user = await ref.watch(authUserProvider.future);
  if (user == null) return null;
  return ref.watch(profileRepositoryProvider).fetch(user.id);
});

final sessionStatusProvider = Provider<SessionStatus>((ref) {
  final user = ref.watch(authUserProvider);
  if (user.isLoading && !user.hasValue) return SessionStatus.loading;
  if (user.hasError) return SessionStatus.error;
  if (user.value == null) return SessionStatus.signedOut;

  final profile = ref.watch(profileProvider);
  if (profile.isLoading) return SessionStatus.loading;
  if (profile.hasError) return SessionStatus.error;
  final value = profile.value;
  if (value == null) return SessionStatus.loading;
  return value.onboarded ? SessionStatus.ready : SessionStatus.needsOnboarding;
});
