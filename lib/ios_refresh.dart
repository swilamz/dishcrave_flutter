import 'package:flutter/cupertino.dart';

class IosRefreshControl extends StatelessWidget {
  const IosRefreshControl({super.key, required this.onRefresh});
  final Future<void> Function() onRefresh;
  @override
  Widget build(BuildContext context) => CupertinoSliverRefreshControl(
    onRefresh: onRefresh,
    builder: (context, mode, pulledExtent, trigger, indicatorExtent) {
      final progress = (pulledExtent / trigger).clamp(0.0, 1.0);
      return Center(
        child: Opacity(
          opacity: progress,
          child:
              mode == RefreshIndicatorMode.refresh ||
                  mode == RefreshIndicatorMode.armed
              ? const CupertinoActivityIndicator(
                  radius: 11,
                  color: CupertinoColors.systemGrey,
                )
              : CupertinoActivityIndicator.partiallyRevealed(
                  radius: 11,
                  color: CupertinoColors.systemGrey,
                  progress: progress,
                ),
        ),
      );
    },
  );
}

class IosRefreshView extends StatelessWidget {
  const IosRefreshView({
    super.key,
    required this.onRefresh,
    required this.children,
    this.keyboardDismissBehavior = ScrollViewKeyboardDismissBehavior.manual,
  });
  final Future<void> Function() onRefresh;
  final List<Widget> children;
  final ScrollViewKeyboardDismissBehavior keyboardDismissBehavior;
  @override
  Widget build(BuildContext context) => CustomScrollView(
    keyboardDismissBehavior: keyboardDismissBehavior,
    physics: const BouncingScrollPhysics(
      parent: AlwaysScrollableScrollPhysics(),
    ),
    slivers: [
      IosRefreshControl(onRefresh: onRefresh),
      SliverList.list(children: children),
    ],
  );
}
