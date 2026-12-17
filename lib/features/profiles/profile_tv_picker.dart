import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/profiles/viewer_profile_avatar.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/ui/image_fade.dart';
import '../../core/tv/tv_focusable.dart';
import '../../core/tv/tv_list_focusable.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'profile_avatar_widgets.dart';

/// TV profile picker, extracted from the profiles screen state as its own
/// widget class (god-file split round 1). Behaviour, focus order and text
/// are unchanged; state dependencies arrive as fields/callbacks.
class TvProfilePicker extends StatelessWidget {
  const TvProfilePicker({
    super.key,
    required this.backdropProvider,
    required this.backdropUrl,
    required this.backdropWidth,
    required this.profileStore,
    required this.accountPhoto,
    required this.onSwitchTo,
    required this.onEdit,
    required this.onOpenProfileManager,
    required this.withLockBadge,
  });

  final ImageProvider<Object>? backdropProvider;
  final ImageUrl? backdropUrl;
  final int backdropWidth;
  final ViewerProfileStore profileStore;
  final String? accountPhoto;
  final Future<void> Function(ViewerProfile profile,
      {BuildContext? avatarContext}) onSwitchTo;
  final Future<void> Function([ViewerProfile? profile, int initialAvatar])
      onEdit;
  final VoidCallback onOpenProfileManager;
  final Widget Function(ViewerProfile profile, Widget avatar) withLockBadge;

  @override
  Widget build(BuildContext context) => _buildTvProfilePicker(
        backdropProvider: backdropProvider,
        backdropUrl: backdropUrl,
        backdropWidth: backdropWidth,
      );

  Widget _buildTvProfilePicker({
    required ImageProvider<Object>? backdropProvider,
    required ImageUrl? backdropUrl,
    required int backdropWidth,
  }) => Scaffold(
    backgroundColor: AppColors.bg,
    body: Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(-0.7, -0.8),
              radius: 1.4,
              colors: [AppColors.surface2, AppColors.bg],
            ),
          ),
        ),
        Positioned.fill(
          key: const ValueKey('tv-profile-picker-art-panel'),
          child: backdropProvider == null
              ? const SizedBox.shrink()
              : ExcludeSemantics(
                  child: IgnorePointer(
                    child: AnimatedSwitcher(
                      key: const ValueKey('profile-picker-backdrop-switcher'),
                      duration: const Duration(milliseconds: 900),
                      reverseDuration: const Duration(milliseconds: 700),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      transitionBuilder: (child, animation) => FadeTransition(
                        opacity: CurvedAnimation(
                          parent: animation,
                          curve: Curves.easeOutCubic,
                          reverseCurve: Curves.easeInCubic,
                        ),
                        child: child,
                      ),
                      child: SizedBox.expand(
                        key: ValueKey(backdropUrl),
                        child: Image(
                          key: const ValueKey('profile-picker-backdrop-image'),
                          image: ResizeImage(
                            backdropProvider,
                            width: backdropWidth,
                          ),
                          fit: BoxFit.cover,
                          alignment: Alignment.centerRight,
                          frameBuilder: imageFadeIn,
                          errorBuilder: (_, _, _) => const SizedBox.shrink(),
                        ),
                      ),
                    ),
                  ),
                ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  stops: const [0, 0.3, 0.52, 0.76, 1],
                  colors: [
                    AppColors.bg.withValues(alpha: 0.98),
                    AppColors.bg.withValues(alpha: 0.92),
                    AppColors.bg.withValues(alpha: 0.62),
                    AppColors.bg.withValues(alpha: 0.16),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0, 0.24, 0.72, 1],
                  colors: [
                    AppColors.bg.withValues(alpha: 0.12),
                    Colors.transparent,
                    Colors.transparent,
                    AppColors.bg.withValues(alpha: 0.2),
                  ],
                ),
              ),
            ),
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(44, 28, 28, 28),
            child: Row(
              children: [
                Expanded(
                  flex: 4,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: ValueListenableBuilder<int>(
                        valueListenable: profileStore.revision,
                        builder: (context, _, _) {
                          final lastName = profileStore.active.value?.name;
                          final profiles = profileStore.profiles;
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                "Who's watching?",
                                style: AppText.title.copyWith(
                                  fontSize: 34,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                lastName == null
                                    ? 'Pick up where you left off.'
                                    : 'Ready for the next watch, $lastName?',
                                style: AppText.body.copyWith(
                                  color: AppColors.textSecondary,
                                  fontSize: 17,
                                ),
                              ),
                              const SizedBox(height: 22),
                              Expanded(
                                child: SingleChildScrollView(
                                  child: Column(
                                    children: [
                                      for (var i = 0; i < profiles.length; i++)
                                        _tvProfileChoice(
                                          profiles[i],
                                          autofocus: i == 0,
                                        ),
                                      if (profiles.length <
                                          ViewerProfileStore.maxProfiles)
                                        _tvAddProfileChoice(),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                              Align(
                                alignment: AlignmentDirectional.centerStart,
                                child: ManageProfilesButton(isTv: true, onOpenProfileManager: onOpenProfileManager),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                ),
                const Expanded(flex: 6, child: SizedBox.expand()),
              ],
            ),
          ),
        ),
      ],
    ),
  );

  Widget _tvProfileChoice(ViewerProfile profile, {required bool autofocus}) {
    final selected = profileStore.activeId == profile.id;
    final photo = profilePhotoForFace(
      profile: profile,
      accountPhotoUrl: ImageUrl.fromNullable(accountPhoto),
    );
    final avatarKey = GlobalKey<ProfileAvatarTapTargetState>();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: TvListFocusable(
        autofocus: autofocus,
        semanticLabel: 'Select profile ${profile.name}',
        variant: TvFocusVariant.none,
        onTap: () {
          final avatar = avatarKey.currentState;
          if (avatar == null) {
            onSwitchTo(profile);
          } else {
            avatar.runSelection();
          }
        },
        builder: (focused) => Align(
          alignment: AlignmentDirectional.centerStart,
          child: AnimatedContainer(
            key: ValueKey('tv-profile-choice-${profile.id}'),
            duration: const Duration(milliseconds: 150),
            curve: Curves.easeOutCubic,
            width: 360,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: focused
                  ? Colors.white
                  : selected
                  ? AppColors.surface.withValues(alpha: 0.82)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(36),
            ),
            child: Row(
              children: [
                withLockBadge(
                  profile,
                  ProfileAvatarTapTarget(
                    key: avatarKey,
                    profileId: ProfileId(profile.id),
                    diameter: 64,
                    fill: viewerProfileAvatarColor(profile.avatar),
                    shape: profileAvatarOutline,
                    onTap: () => onSwitchTo(profile),
                    child: ProfileAvatarFace(
                      profile: profile,
                      photoUrl: ImageUrl.fromNullable(photo),
                      iconSize: 28,
                      photoDiameter: 64,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        profile.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.headline.copyWith(
                          color: focused
                              ? AppColors.bg
                              : selected
                              ? AppColors.textPrimary
                              : AppColors.textSecondary,
                          fontSize: 19,
                          fontWeight: selected
                              ? FontWeight.w700
                              : FontWeight.w600,
                        ),
                      ),
                      if (profile.isKids)
                        Text(
                          'KIDS',
                          style: AppText.overline.copyWith(
                            color: focused ? AppColors.bg : AppColors.accent,
                          ),
                        ),
                    ],
                  ),
                ),
                if (selected)
                  Icon(
                    Icons.check_circle_rounded,
                    color: AppColors.accent,
                    size: 22,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _tvAddProfileChoice() => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: TvListFocusable(
      semanticLabel: 'Add profile',
      variant: TvFocusVariant.none,
      onTap: () =>
          onEdit(null, defaultAvatarForNewProfile(profileStore.profiles.length)),
      builder: (focused) => Align(
        alignment: AlignmentDirectional.centerStart,
        child: AnimatedContainer(
          key: const ValueKey('tv-profile-choice-add'),
          duration: const Duration(milliseconds: 150),
          width: 360,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: focused ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(36),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 64,
                height: 64,
                child: Icon(
                  Icons.add_rounded,
                  size: 38,
                  color: focused ? AppColors.bg : AppColors.textSecondary,
                ),
              ),
              const SizedBox(width: 12),
              Text(
                'Add profile',
                style: AppText.headline.copyWith(
                  color: focused ? AppColors.bg : AppColors.textSecondary,
                  fontSize: 19,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

}

/// "Manage profiles" affordance shared by the phone and TV pickers,
/// extracted with [TvProfilePicker] (god-file split round 1).
class ManageProfilesButton extends StatelessWidget {
  const ManageProfilesButton({
    super.key,
    required this.isTv,
    required this.onOpenProfileManager,
  });

  final bool isTv;
  final VoidCallback onOpenProfileManager;

  @override
  Widget build(BuildContext context) => _manageProfilesButton(isTv);

  Widget _manageProfilesButton(bool isTv) {
    if (isTv) {
      return TvListFocusable(
        waitForKeyUp: true,
        semanticLabel: 'Manage profiles',
        onTap: onOpenProfileManager,
        builder: (focused) => AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: focused
                ? Colors.white
                : Colors.white.withValues(alpha: 0.12),
          ),
          child: Icon(
            Icons.manage_accounts_rounded,
            size: 24,
            color: focused ? AppColors.bg : AppColors.textPrimary,
          ),
        ),
      );
    }

    return TextButton.icon(
      onPressed: onOpenProfileManager,
      icon: const Icon(Icons.edit_rounded, size: 18),
      label: const Text('Manage profiles'),
      style: TextButton.styleFrom(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: AppColors.hairline),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      ),
    );
  }

}
