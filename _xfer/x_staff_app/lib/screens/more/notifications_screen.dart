import 'package:flutter/cupertino.dart';

import '../../controllers/session.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/json.dart';
import '../../data/repository.dart';
import '../../widgets/async.dart';
import '../../widgets/ui.dart';
import '../customers/customer_screen.dart';
import '../inventory/item_screen.dart';
import '../orders/order_screen.dart';
import '../production/task_screen.dart';
import '../store/online_order_screen.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final _list = GlobalKey<PagedListPageState>();

  void _open(Json n) {
    final t = n.m('target');
    final id = t.s('id');
    if (id.isEmpty) return;
    switch (t.s('type')) {
      case 'order':
        push(context, OrderScreen(id: id));
      case 'customer':
        push(context, CustomerScreen(id: id));
      case 'task':
        push(context, TaskScreen(id: id));
      case 'item':
        push(context, ItemScreen(id: id));
      case 'shop_order':
        push(context, OnlineOrderScreen(id: id));
    }
  }

  @override
  Widget build(BuildContext context) {
    return PagedListPage(
      key: _list,
      title: 'Notifications',
      previousPageTitle: 'Back',
      fetch: (page, q) => Repo.notifications(page: page),
      trailing: CupertinoButton(
        padding: EdgeInsets.zero,
        child: const Text('Read All'),
        onPressed: () async {
          await guard(context, Repo.readAllNotifications);
          Session.to.unread.value = 0;
          _list.currentState?.refresh();
        },
      ),
      empty: const EmptyState(icon: CupertinoIcons.bell_slash, title: 'No notifications', message: 'Alerts about orders, stock and the workroom appear here.'),
      itemBuilder: (context, n, refresh) {
        final unread = n['read_at'] == null;
        return Cell(
          leading: Container(
            width: 10,
            alignment: Alignment.center,
            child: unread
                ? Container(width: 9, height: 9, decoration: BoxDecoration(color: CupertinoDynamicColor.resolve(AppColors.blue, context), shape: BoxShape.circle))
                : null,
          ),
          title: n.s('title'),
          subtitle: [if (n.so('body') != null) n.s('body'), Fmt.relative(n.s('created_at'))].join('\n'),
          maxLines: 2,
          onTap: () async {
            if (unread) {
              Repo.readNotification(n.s('id')).then((_) => Session.to.refreshUnread()).catchError((_) {});
              n['read_at'] = DateTime.now().toIso8601String();
              setState(() {});
            }
            _open(n);
          },
        );
      },
    );
  }
}
