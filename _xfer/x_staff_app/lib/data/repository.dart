import '../core/api.dart';
import 'json.dart';

/// Every call the app makes to /api/v1, in one place.
class Repo {
  Repo._();
  static final Api _api = Api.I;

  static Json _data(Json body) => body['data'] is Map ? Map<String, dynamic>.from(body['data']) : <String, dynamic>{};
  static List<Json> _list(Json body) {
    final d = body['data'];
    return d is List ? d.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : <Json>[];
  }

  /* ------------------------------ account ------------------------------ */

  static Future<Json> login(String login, String password, String device) async =>
      _data(await _api.post('/auth/login', body: {'login': login, 'password': password, 'device_name': device}));

  static Future<Json> googleLogin(String idToken, String device) async =>
      _data(await _api.post('/auth/google', body: {'id_token': idToken, 'device_name': device}));
  static Future<Json> onboardingOptions() async => _data(await _api.get('/auth/onboarding'));
  static Future<Json> onboarding(Json body) async => _data(await _api.post('/auth/onboarding', body: body));

  static Future<Json> me() async => _data(await _api.get('/me'));
  static Future<void> logout() => _api.post('/auth/logout');
  static Future<void> changePassword(String current, String next) => _api.post('/auth/password',
      body: {'current_password': current, 'password': next, 'password_confirmation': next});
  static Future<List<Json>> tenants() async => _list(await _api.get('/tenants'));
  static Future<Json> currentTenant() async => _data(await _api.get('/tenants/current'));
  static Future<List<Json>> staff() async => _list(await _api.get('/staff'));

  /* ------------------------- dashboard & alerts ------------------------ */

  static Future<Json> dashboard() async => _data(await _api.get('/dashboard'));

  /* ------------------------ messages & appointments ------------------------ */

  static Future<Json> messageOrderCustomer(String orderId, String text) async =>
      _data(await _api.post('/orders/$orderId/messages', body: {'text': text}, idempotent: true));
  static Future<List<Json>> appointments({String? from, int days = 7, int? staff}) async =>
      _list(await _api.get('/appointments', query: {'from': from, 'days': '$days', 'staff': staff?.toString()}));
  static Future<Json> appointmentMeta() async => _data(await _api.get('/appointments/meta'));
  static Future<Json> appointment(String id) async => _data(await _api.get('/appointments/$id'));
  static Future<Json> bookAppointment(Json body) async => _data(await _api.post('/appointments', body: body, idempotent: true));
  static Future<Json> rescheduleAppointment(String id, String startsAt, {int? minutes}) async =>
      _data(await _api.post('/appointments/$id/reschedule', body: {'starts_at': startsAt, if (minutes != null) 'duration_minutes': minutes}));
  static Future<Json> appointmentStatus(String id, String status, {String? note}) async =>
      _data(await _api.post('/appointments/$id/status', body: {'status': status, if (note != null && note.isNotEmpty) 'note': note}));

  /* ------------------------- customer materials ------------------------ */

  static Future<PageOf<Json>> materials({String show = 'with_house', String? q, String? customer, String? order, int page = 1}) async =>
      PageOf.from(await _api.get('/materials', query: {'show': show, 'q': q, 'customer': customer, 'order': order, 'page': page}));
  static Future<Json> materialsMeta() async => _data(await _api.get('/materials/meta'));
  static Future<Json> material(String id) async => _data(await _api.get('/materials/$id'));
  static Future<Json> materialLookup(String code) async => _data(await _api.get('/materials/lookup', query: {'code': code}));
  static Future<Json> receiveMaterial(Map<String, String> fields, List<String> photos) async =>
      _data(await _api.multipart('/materials', fields: fields, files: photos.isEmpty ? const {} : {'photos[]': photos}, idempotent: true));
  static Future<Json> updateMaterial(String id, Json body) async => _data(await _api.patch('/materials/$id', body: body));
  static Future<Json> addMaterialPhotos(String id, List<String> photos) async =>
      _data(await _api.multipart('/materials/$id/photos', files: {'photos[]': photos}));
  static Future<Json> moveMaterial(String id, String to, {String? location}) async =>
      _data(await _api.post('/materials/$id/move', body: {'to': to, 'location': location}));
  static Future<Json> closeMaterial(String id, String how, String note) async =>
      _data(await _api.post('/materials/$id/close', body: {'how': how, 'note': note}));
  static Future<Json> noteMaterial(String id, String note) async => _data(await _api.post('/materials/$id/notes', body: {'note': note}));
  static Future<Json> returnMaterials(Json body) async => _data(await _api.post('/materials/return', body: body, idempotent: true));
  static Future<Json> remindAboutMaterials(String customerId, List<String> channels) async =>
      _data(await _api.post('/customers/$customerId/materials/remind', body: {'channels': channels}));

  /* ---------------------------- online store --------------------------- */

  static Future<Json> storeSummary() async => _data(await _api.get('/store/summary'));
  static Future<Json> storeMeta() async => _data(await _api.get('/store/meta'));
  static Future<List<Json>> storeVariants({String? q}) async => _list(await _api.get('/store/variants', query: {'q': q}));
  static Future<PageOf<Json>> shopOrders({String tab = 'action', String? q, int page = 1}) async =>
      PageOf.from(await _api.get('/store/orders', query: {'tab': tab, 'q': q, 'page': page}));
  static Future<Json> shopOrder(String id) async => _data(await _api.get('/store/orders/$id'));
  static Future<Json> takeShopOrder(Json body, {required String key}) async => _data(await _api.post('/store/orders', body: body, key: key));
  static Future<Json> acceptShopOrder(String id, {String? note}) async =>
      _data(await _api.post('/store/orders/$id/accept', body: {if (note != null && note.isNotEmpty) 'note': note}, idempotent: true));
  static Future<Json> reviseShopOrder(String id, Json body) async => _data(await _api.post('/store/orders/$id/revise', body: body));
  static Future<Json> shopOrderPayment(String id, Json body, {required String key}) async =>
      _data(await _api.post('/store/orders/$id/payments', body: body, key: key));
  static Future<Json> rejectShopProof(String id, String reason) async =>
      _data(await _api.post('/store/orders/$id/reject-proof', body: {'reason': reason}));
  static Future<Json> advanceShopOrder(String id, Json body) async =>
      _data(await _api.post('/store/orders/$id/advance', body: body, idempotent: true));
  static Future<Json> cancelShopOrder(String id, String reason) async =>
      _data(await _api.post('/store/orders/$id/cancel', body: {'reason': reason}));
  static Future<Json> noteShopOrder(String id, String note, {bool customerVisible = false}) async =>
      _data(await _api.post('/store/orders/$id/notes', body: {'note': note, 'customer_visible': customerVisible}, idempotent: true));

  static Future<PageOf<Json>> shopProducts({String? q, String show = 'all', int page = 1}) async =>
      PageOf.from(await _api.get('/store/products', query: {'q': q, 'show': show, 'page': page}));
  static Future<Json> shopProduct(String id) async => _data(await _api.get('/store/products/$id'));
  static Future<Json> updateShopProduct(String id, Json body) async => _data(await _api.patch('/store/products/$id', body: body));
  static Future<Json> addShopImages(String id, List<String> paths) async =>
      _data(await _api.multipart('/store/products/$id/images', files: {'images[]': paths}));
  static Future<Json> coverShopImage(String id, int imageId) async => _data(await _api.post('/store/products/$id/images/$imageId/cover'));
  static Future<Json> deleteShopImage(String id, int imageId) async => _data(await _api.delete('/store/products/$id/images/$imageId'));
  static Future<Json> sortShopImages(String id, List<int> order) async =>
      _data(await _api.post('/store/products/$id/images/sort', body: {'order': order}));

  /* ----------------------------- attendance ---------------------------- */

  static Future<Json> attendanceScan(String code) async => _data(await _api.post('/attendance/scan', body: {'code': code}));
  static Future<Json> myAttendance({int days = 14}) async => _data(await _api.get('/attendance/me', query: {'days': '$days'}));
  static Future<Json> attendanceDay({String? date}) async => _data(await _api.get('/attendance', query: {'date': date}));
  static Future<Json> attendanceAdd(Json body) async => _data(await _api.post('/attendance', body: body, idempotent: true));
  static Future<PageOf<Json>> notifications({int page = 1}) async =>
      PageOf.from(await _api.get('/notifications', query: {'page': page}));
  static Future<void> readNotification(String id) => _api.post('/notifications/$id/read');
  static Future<void> readAllNotifications() => _api.post('/notifications/read-all');

  /* ------------------------------ customers ---------------------------- */

  static Future<PageOf<Json>> customers({String? q, int page = 1}) async =>
      PageOf.from(await _api.get('/customers', query: {'q': q, 'page': page, 'per_page': 30}));
  static Future<Json> customer(String id) async => _data(await _api.get('/customers/$id'));
  static Future<Json> createCustomer(Json body, {bool confirmDuplicate = false, String? key}) async => _data(await _api
      .post('/customers', body: {...body, if (confirmDuplicate) 'confirm_duplicate': true}, key: key ?? Api.newKey()));
  static Future<Json> updateCustomer(String id, Json body) async => _data(await _api.patch('/customers/$id', body: body));
  static Future<List<Json>> timeline(String id) async => _list(await _api.get('/customers/$id/timeline'));
  static Future<Json> addFollowUp(String id, Json body) async =>
      _data(await _api.post('/customers/$id/follow-ups', body: body, idempotent: true));

  /* ----------------------------- measurements -------------------------- */

  static Future<List<Json>> templates() async => _list(await _api.get('/measurement-templates'));
  static Future<List<Json>> measurementParameters() async => _list(await _api.get('/measurement-parameters'));
  static Future<Json> quickTemplate(Json body) async =>
      _data(await _api.post('/measurement-templates/quick', body: body, idempotent: true));
  static Future<List<Json>> sessions(String customerId) async =>
      _list(await _api.get('/customers/$customerId/measurement-sessions'));
  static Future<Json> session(String id, {String? unit}) async =>
      _data(await _api.get('/measurement-sessions/$id', query: {'unit': unit}));
  static Future<Json> createSession(String customerId, Json body) async =>
      _data(await _api.post('/customers/$customerId/measurement-sessions', body: body, idempotent: true));
  static Future<Json> updateSession(String id, Json body) async =>
      _data(await _api.patch('/measurement-sessions/$id', body: body));
  static Future<Json> submitSession(String id) async =>
      _data(await _api.post('/measurement-sessions/$id/submit', idempotent: true));
  static Future<Json> approveSession(String id) async =>
      _data(await _api.post('/measurement-sessions/$id/approve', idempotent: true));
  static Future<Json> rejectSession(String id, String reason) async =>
      _data(await _api.post('/measurement-sessions/$id/reject', body: {'reason': reason}));
  static Future<Json> comparison(String id, {String? unit}) async =>
      _data(await _api.get('/measurement-sessions/$id/comparison', query: {'unit': unit}));
  static Future<Json> sendMeasurementLink(String customerId, int versionId, {int days = 7, String? message}) async =>
      _data(await _api.post('/customers/$customerId/measurement-requests',
          body: {'template_version_id': versionId, 'days': days, if (message != null && message.isNotEmpty) 'message': message},
          idempotent: true));

  /* ------------------------------ catalogue ---------------------------- */

  static Future<PageOf<Json>> styles({String? q, int page = 1}) async =>
      PageOf.from(await _api.get('/styles', query: {'q': q, 'page': page, 'per_page': 30}));
  static Future<Json> style(String id) async => _data(await _api.get('/styles/$id'));
  static Future<Json> publishStyleVersion(int versionId, {String? notes}) async =>
      _data(await _api.post('/style-versions/$versionId/publish', body: {'change_notes': notes}, idempotent: true));
  static Future<Json> uploadStyleImages(String id, List<String> paths) async =>
      _data(await _api.multipart('/styles/$id/images', files: {'images[]': paths}));
  static Future<PageOf<Json>> products({String? q, int page = 1}) async =>
      PageOf.from(await _api.get('/products', query: {'q': q, 'page': page, 'per_page': 30}));
  static Future<Json> product(String id) async => _data(await _api.get('/products/$id'));
  static Future<Json> lookup(String code) async => _data(await _api.get('/products/lookup', query: {'code': code}));

  /* ------------------------------ inventory ---------------------------- */

  static Future<PageOf<Json>> items({String? q, String? type, int page = 1}) async =>
      PageOf.from(await _api.get('/inventory-items', query: {'q': q, 'type': type, 'page': page}));
  static Future<Json> item(String id) async => _data(await _api.get('/inventory-items/$id'));
  static Future<PageOf<Json>> movements({String? item, int page = 1}) async =>
      PageOf.from(await _api.get('/stock-movements', query: {'item': item, 'page': page, 'per_page': 30}));
  static Future<Json> stockCount(Json body) async => _data(await _api.post('/stock-counts', body: body, idempotent: true));
  static Future<Json> transfer(Json body) async => _data(await _api.post('/stock-transfers', body: body, idempotent: true));
  static Future<Json> issueMaterial(Json body) async =>
      _data(await _api.post('/material-issues', body: body, idempotent: true));
  static Future<PageOf<Json>> purchaseOrders({String? status, int page = 1}) async =>
      PageOf.from(await _api.get('/purchase-orders', query: {'status': status, 'page': page}));
  static Future<Json> purchaseOrder(String id) async => _data(await _api.get('/purchase-orders/$id'));
  static Future<Json> submitPurchaseOrder(String id) async => _data(await _api.post('/purchase-orders/$id/submit'));
  static Future<Json> approvePurchaseOrder(String id) async =>
      _data(await _api.post('/purchase-orders/$id/approve', idempotent: true));
  static Future<Json> receiveGoods(Json body) async => _data(await _api.post('/goods-receipts', body: body, idempotent: true));

  /* ------------------------ quotes, orders, money ---------------------- */

  static Future<PageOf<Json>> quotations({String? status, int page = 1}) async =>
      PageOf.from(await _api.get('/quotations', query: {'status': status, 'page': page}));
  static Future<Json> quotation(String id) async => _data(await _api.get('/quotations/$id'));
  static Future<Json> createQuotation(Json body) async => _data(await _api.post('/quotations', body: body, idempotent: true));
  static Future<Json> acceptQuotation(String id, {String? promisedDate}) async =>
      _data(await _api.post('/quotations/$id/accept', body: {'promised_date': promisedDate}, idempotent: true));

  static Future<PageOf<Json>> orders({String? status, String? customer, int page = 1}) async =>
      PageOf.from(await _api.get('/orders', query: {'status': status, 'customer': customer, 'page': page, 'per_page': 30}));
  static Future<Json> order(String id) async => _data(await _api.get('/orders/$id'));
  static Future<Json> createOrder(Json body) async => _data(await _api.post('/orders', body: body, idempotent: true));
  static Future<Json> updateOrder(String id, Json body) async => _data(await _api.patch('/orders/$id', body: body));
  static Future<Json> moveOrder(String id, String status, {String? note, bool? customerVisible}) async =>
      _data(await _api.post('/orders/$id/status-events',
          body: {'status': status, 'note': note, if (customerVisible != null) 'customer_visible': customerVisible}));
  static Future<Json> cancelOrder(String id, String reason) async =>
      _data(await _api.post('/orders/$id/cancel', body: {'reason': reason}));

  static Future<Json> createInvoice(Json body) async => _data(await _api.post('/invoices', body: body, idempotent: true));
  static Future<Json> issueInvoice(String id) async => _data(await _api.post('/invoices/$id/issue'));
  static Future<Json> recordPayment(Json body, {required String key}) async =>
      _data(await _api.post('/payments', body: body, key: key));
  static Future<Json> refund(String paymentId, Json body) async =>
      _data(await _api.post('/payments/$paymentId/refund', body: body, idempotent: true));

  /* ------------------------------ point of sale ------------------------ */

  static Future<Json?> currentShift() async {
    final body = await _api.get('/pos/shifts/current');
    return body['data'] is Map ? Map<String, dynamic>.from(body['data']) : null;
  }

  static Future<Json> openShift(double float, {String? branchCode, String? notes}) async => _data(await _api.post(
      '/pos/shifts/open',
      body: {'opening_float': float, if (branchCode != null) 'branch': branchCode, 'notes': notes},
      idempotent: true));
  static Future<Json> closeShift(String id, double counted, {String? reason}) async => _data(await _api
      .post('/pos/shifts/$id/close', body: {'counted_cash': counted, 'variance_reason': reason}, idempotent: true));

  /// Returns the whole body so the caller can see `replayed`.
  static Future<Json> sale(Json body) => _api.post('/pos/sales', body: body);
  static Future<Json> getSale(String id) async => _data(await _api.get('/pos/sales/$id'));

  /* ------------------------------ production --------------------------- */

  static Future<PageOf<Json>> tasks({String who = 'mine', String? status, String? order, int page = 1}) async =>
      PageOf.from(await _api.get('/production/tasks',
          query: {'who': who, 'status': status, 'order': order, 'page': page, 'per_page': 50}));
  static Future<Json> task(String id) async => _data(await _api.get('/production/tasks/$id'));
  static Future<Json> taskEvent(String id, String type, {String? note, String? photo}) async {
    if (photo != null) {
      return _data(await _api.multipart('/production/tasks/$id/events',
          fields: {'type': type, if (note != null && note.isNotEmpty) 'note': note}, files: {'evidence': [photo]}, idempotent: true));
    }
    return _data(await _api.post('/production/tasks/$id/events', body: {'type': type, 'note': note}, idempotent: true));
  }

  static Future<List<Json>> fittings({String? from, String? to, String? status}) async =>
      _list(await _api.get('/fittings', query: {'from': from, 'to': to, 'status': status}));
  static Future<Json> bookFitting(Json body) async => _data(await _api.post('/fittings', body: body, idempotent: true));
  static Future<Json> recordFitting(String id, Json body) async =>
      _data(await _api.post('/fittings/$id/record', body: body, idempotent: true));
  static Future<Json> qualityCheck(Json body) async =>
      _data(await _api.post('/quality-checks', body: body, idempotent: true));
  static Future<Json> alteration(Json body) async =>
      _data(await _api.post('/alteration-tasks', body: body, idempotent: true));
  static Future<Json> handover(Map<String, String> fields, {String? photo}) async => _data(await _api.multipart(
      '/deliveries',
      fields: fields,
      files: photo == null ? const {} : {'evidence': [photo]},
      idempotent: true));

  /* -------------------------------- projects --------------------------- */

  static Future<PageOf<Json>> projects({String? q, String? status, int page = 1}) async =>
      PageOf.from(await _api.get('/projects', query: {'q': q, 'status': status, 'page': page}));
  static Future<Json> project(String id) async => _data(await _api.get('/projects/$id'));
  static Future<Json> createProject(Json body) async => _data(await _api.post('/projects', body: body, idempotent: true));
  static Future<List<Json>> addParticipants(String id, List<Json> people) async =>
      _list(await _api.post('/projects/$id/participants', body: {'people': people}, idempotent: true));
  static Future<List<Json>> addGarments(String id, Json body) async =>
      _list(await _api.post('/projects/$id/garments', body: body, idempotent: true));
  static Future<Json> addMilestone(String id, Json body) async =>
      _data(await _api.post('/projects/$id/milestones', body: body, idempotent: true));
  static Future<Json> publishMilestone(String id, int milestoneId) async =>
      _data(await _api.post('/projects/$id/milestones/$milestoneId/publish'));
  static Future<Json> postUpdate(String id, {required String body, String? title, bool visible = true, bool publish = false, List<String> photos = const []}) async {
    final fields = {
      'body': body,
      if (title != null && title.isNotEmpty) 'title': title,
      'customer_visible': visible ? '1' : '0',
      'publish': publish ? '1' : '0',
    };
    return _data(await _api.multipart('/projects/$id/updates', fields: fields, files: photos.isEmpty ? const {} : {'images[]': photos}, idempotent: true));
  }

  /* -------------------------------- reports ---------------------------- */

  static Future<List<Json>> reports() async => _list(await _api.get('/reports'));
  static Future<Json> report(String key, {String? period, String? from, String? to}) =>
      _api.get('/reports/$key', query: {'period': period, 'from': from, 'to': to});
}
