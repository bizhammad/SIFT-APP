import 'package:flutter/cupertino.dart';

import '../services/connectivity_service.dart';
import '../services/library_repository.dart';
import '../theme/sift_theme.dart';

/// Small pill under the status bar while the server can't be reached.
/// Everything saved keeps working; changes wait and sync later.
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final net = ConnectivityService.instance;
    final repo = LibraryRepository.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([net, repo]),
      builder: (context, _) {
        final show = net.offline && net.checked;
        final pending = repo.pendingCount;
        return IgnorePointer(
          ignoring: !show,
          child: AnimatedSlide(
            offset: show ? Offset.zero : const Offset(0, -1.5),
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            child: AnimatedOpacity(
              opacity: show ? 1 : 0,
              duration: const Duration(milliseconds: 200),
              child: SafeArea(
                bottom: false,
                child: Center(
                  child: GestureDetector(
                    onTap: net.check,
                    child: Container(
                      key: const ValueKey('offline-banner'),
                      margin: const EdgeInsets.only(top: 4),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                      decoration: ShapeDecoration(
                        shape: const StadiumBorder(),
                        color: SiftColors.text.withValues(alpha: 0.88),
                        shadows: SiftShadows.floating,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(CupertinoIcons.wifi_slash, size: 14, color: SiftColors.goldMid),
                          const SizedBox(width: 8),
                          Text(
                            pending > 0
                                ? 'Offline · $pending ${pending == 1 ? 'change' : 'changes'} waiting to sync'
                                : "Offline · showing what's saved on this device",
                            style: SiftText.labelMd.copyWith(color: SiftColors.textInverted),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
