import 'package:flutter/cupertino.dart';

import '../core/format.dart';
import '../core/theme.dart';
import 'ui.dart';

/// Consistent colours for every status the platform uses.
class Status {
  Status._();

  static Color color(String? status) {
    switch (status) {
      case 'draft':
      case 'blocked':
      case 'planning':
      case 'pending_payment':
      case 'unpaid':
        return AppColors.grey;
      case 'awaiting_confirmation':
        return AppColors.orange;
      case 'processing':
        return AppColors.indigoSys;
      case 'shipped':
        return AppColors.blue;
      case 'ready_for_pickup':
        return AppColors.green;
      case 'refunded':
        return AppColors.red;
      case 'confirmed':
      case 'sent':
      case 'scheduled':
      case 'pending':
      case 'pending_approval':
      case 'submitted':
      case 'issued':
        return AppColors.blue;
      case 'in_production':
      case 'in_progress':
      case 'active':
      case 'approved':
      case 'partially_received':
      case 'partially_paid':
        return AppColors.indigoSys;
      case 'fitting':
      case 'on_hold':
      case 'rescheduled':
      case 'rejected':
      case 'sent_back':
      case 'watch':
      case 'past_due':
      case 'expired':
        return AppColors.orange;
      case 'ready':
      case 'done':
      case 'attended':
      case 'paid':
      case 'received':
      case 'accepted':
      case 'open':
        return AppColors.green;
      case 'delivered':
      case 'closed':
      case 'completed':
        return AppColors.teal;
      case 'cancelled':
      case 'void':
      case 'voided':
      case 'no_show':
      case 'high':
      case 'failed':
      case 'revoked':
        return AppColors.red;
      default:
        return AppColors.grey;
    }
  }

  static Widget pill(String? status, {String? label}) =>
      Pill(label ?? Fmt.words(status), color: color(status));

  static IconData orderIcon(String? status) {
    switch (status) {
      case 'draft':
        return CupertinoIcons.doc;
      case 'confirmed':
        return CupertinoIcons.checkmark_seal;
      case 'in_production':
        return CupertinoIcons.scissors;
      case 'fitting':
        return CupertinoIcons.person_crop_rectangle;
      case 'ready':
        return CupertinoIcons.bag;
      case 'delivered':
      case 'closed':
        return CupertinoIcons.checkmark_circle;
      case 'cancelled':
        return CupertinoIcons.xmark_circle;
      default:
        return CupertinoIcons.circle;
    }
  }

  /// "Due in 3 days" / "2 days late" with a colour.
  static (String, Color) due(String? date, {bool done = false}) {
    final d = Fmt.daysUntil(date);
    if (d == null) return ('No date', AppColors.secondary);
    if (done) return (Fmt.day(date), AppColors.secondary);
    if (d < 0) return ('${Fmt.plural(-d, 'day')} late', AppColors.red);
    if (d == 0) return ('Due today', AppColors.orange);
    if (d == 1) return ('Due tomorrow', AppColors.orange);
    if (d <= 7) return ('Due in $d days', AppColors.label);
    return ('Due ${Fmt.dayShort(date)}', AppColors.secondary);
  }
}

/// The order flow from the platform (App\Support\Orders\OrderStatus), for "Move to…".
class OrderFlow {
  OrderFlow._();

  static const labels = {
    'draft': 'Draft',
    'confirmed': 'Confirmed',
    'in_production': 'In production',
    'fitting': 'Fitting',
    'ready': 'Ready',
    'delivered': 'Delivered',
    'closed': 'Closed',
    'cancelled': 'Cancelled',
  };

  /// Allowed next steps (cancel is a separate action).
  static const next = {
    'draft': ['confirmed'],
    'confirmed': ['in_production', 'ready'],
    'in_production': ['fitting', 'ready'],
    'fitting': ['in_production', 'ready'],
    'ready': ['delivered', 'fitting'],
    'delivered': ['closed'],
    'closed': <String>[],
    'cancelled': <String>[],
  };

  static const open = ['confirmed', 'in_production', 'fitting', 'ready'];

  static int step(String? s) => const ['draft', 'confirmed', 'in_production', 'fitting', 'ready', 'delivered', 'closed'].indexOf(s ?? '');
}
