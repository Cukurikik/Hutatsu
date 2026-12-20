import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hutatsu/core/routing/app_navigator.dart';
import 'package:hutatsu/core/routing/app_routes.dart';

import '../../core/mode/content_mode.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/ui/buttons.dart';
import '../../core/ui/states.dart';
import '../../l10n/l10n.dart';
import '../auth/auth_cubit.dart';

/// Library empty / sign-in surface: signed-out viewers get the
/// sign-in prompt, signed-in viewers the per-mode empty message.
class LibraryEmptyState extends StatelessWidget {
  const LibraryEmptyState({super.key, required this.mode});

  final ContentMode mode;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthCubit>().state;
    if (!auth.isLoggedIn) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.bookmark_outline,
                size: 56,
                color: AppColors.textTertiary,
              ),
              const SizedBox(height: 16),
              Text(
                context.l10n.signInToBuildYourList,
                style: AppText.headline,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                context.l10n.signInToBuildYourListDesc,
                style: AppText.body,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: 180,
                child: PrimaryButton(
                  pill: true,
                  label: context.l10n.signIn,
                  onPressed: () =>
                      Navigator.of(context).pushLogin<void>(),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return EmptyState(
      icon: Icons.bookmark_outline,
      message: myListEmptyMessage(context.l10n, mode),
      actionLabel: context.l10n.findSomething,
      onAction: () =>
          Navigator.of(context).pushSearch<void>(SearchRouteArgs()),
    );
  }
}

/// EmptyState message for My List's per-status/type filter turning up
/// nothing (the mode filter itself is applied before this).
/// Anime mode's wording is unchanged; a reading mode names its own
/// content type instead of the generic "Nothing".
String myListFilteredEmptyMessage(AppLocalizations l10n, ContentMode mode) =>
    switch (mode) {
      ContentMode.anime => l10n.nothingHereInThisFilter,
      ContentMode.manga => l10n.noMangaHereInThisFilter,
      ContentMode.novel => l10n.noNovelsHereInThisFilter,
    };

/// EmptyState message for a genuinely empty My List (nothing saved
/// yet, of ANY type). Anime mode's wording is unchanged.
String myListEmptyMessage(AppLocalizations l10n, ContentMode mode) =>
    switch (mode) {
      ContentMode.anime => l10n.titlesYouAddAppearHere,
      ContentMode.manga => l10n.mangaYouAddAppearHere,
      ContentMode.novel => l10n.novelsYouAddAppearHere,
    };
