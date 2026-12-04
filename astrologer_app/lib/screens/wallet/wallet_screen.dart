import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';
import '../../l10n/app_strings.dart';
import '../../models/astrologer.dart';
import '../../services/api_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_shimmer.dart';

class WalletScreen extends StatefulWidget {
  final double? initialAmount;
  const WalletScreen({super.key, this.initialAmount});

  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  late Razorpay _razorpay;
  WalletData? _wallet;
  List<WalletTransaction> _transactions = [];
  List<SubscriptionPlan> _plans = [];
  bool _isLoading = true;
  double _pendingAmount = 0;

  final List<double> _quickAmounts = [100, 200, 500, 1000, 2000, 5000];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _razorpay = Razorpay();
    _razorpay.on(Razorpay.EVENT_PAYMENT_SUCCESS, _onPaymentSuccess);
    _razorpay.on(Razorpay.EVENT_PAYMENT_ERROR, _onPaymentError);
    _razorpay.on(Razorpay.EVENT_EXTERNAL_WALLET, _onExternalWallet);
    _loadData().then((_) {
      if (widget.initialAmount != null && mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _showAddMoneySheet(presetAmount: widget.initialAmount));
      }
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _razorpay.clear();
    super.dispose();
  }

  void _onPaymentSuccess(PaymentSuccessResponse response) async {
    try {
      final updated = await ApiService.verifyAndCredit({
        'order_id': response.orderId,
        'payment_id': response.paymentId,
        'signature': response.signature,
        'amount': _pendingAmount,
      });
      if (mounted) {
        setState(() => _wallet = updated);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('₹${_pendingAmount.toInt()} added to wallet!'),
          backgroundColor: context.clr.success,
        ));
        _loadData();
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Payment verification failed: $e'), backgroundColor: context.clr.error),
      );
    }
  }

  void _onPaymentError(PaymentFailureResponse response) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Payment failed: ${response.message}'), backgroundColor: context.clr.error),
    );
  }

  void _onExternalWallet(ExternalWalletResponse response) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('External wallet: ${response.walletName}')),
    );
  }

  Future<void> _loadData() async {
    try {
      final results = await Future.wait([
        ApiService.getWallet(),
        ApiService.getTransactions(),
        ApiService.getSubscriptionPlans(),
      ]);
      if (mounted) setState(() {
        _wallet = results[0] as WalletData;
        _transactions = results[1] as List<WalletTransaction>;
        _plans = results[2] as List<SubscriptionPlan>;
        _isLoading = false;
      });
    } catch (_) {
      // Never show sample data in place of the real wallet
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Couldn't load your wallet. Check your connection and try again.")));
      }
    }
  }



  void _showAddMoneySheet({double? presetAmount}) {
    double _selectedAmount = presetAmount ?? 200;
    final _customCtrl = TextEditingController(text: presetAmount != null && !_quickAmounts.contains(presetAmount) ? presetAmount.toInt().toString() : '');

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.clr.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => StatefulBuilder(builder: (ctx, setS) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 30),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(ctx.s.addMoneyToWallet, style: TextStyle(fontSize: AppFontSize.subsection, fontWeight: FontWeight.bold, color: context.clr.txtPrimary))),
            IconButton(icon: Icon(Icons.close, color: context.clr.txtMuted), onPressed: () => Navigator.pop(ctx)),
          ]),
          const SizedBox(height: 16),
          Wrap(spacing: 10, runSpacing: 10, children: _quickAmounts.map((amt) => GestureDetector(
            onTap: () => setS(() { _selectedAmount = amt; _customCtrl.text = ''; }),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              decoration: BoxDecoration(
                color: _selectedAmount == amt ? context.clr.accent : context.clr.card,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _selectedAmount == amt ? context.clr.accent : context.clr.border),
              ),
              child: Text('₹${amt.toInt()}', style: TextStyle(color: _selectedAmount == amt ? Colors.white : context.clr.txtSecondary, fontWeight: FontWeight.w600)),
            ),
          )).toList()),
          const SizedBox(height: 16),
          TextField(
            controller: _customCtrl,
            keyboardType: TextInputType.number,
            style: TextStyle(color: context.clr.txtPrimary),
            onChanged: (v) => setS(() => _selectedAmount = double.tryParse(v) ?? _selectedAmount),
            decoration: InputDecoration(labelText: ctx.s.customAmount, prefixText: '₹ '),
          ),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: () { Navigator.pop(ctx); _processPayment(_selectedAmount); },
            icon: const Icon(Icons.payment),
            label: Text('Pay ₹${_selectedAmount.toInt()}'),
          ),
          const SizedBox(height: 8),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.lock, size: 12, color: context.clr.txtMuted),
            const SizedBox(width: 4),
            Text(context.s.securedByRazorpay, style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.micro)),
          ]),
        ]),
      )),
    );
  }

  Future<void> _processPayment(double amount) async {
    try {
      _pendingAmount = amount;
      final order = await ApiService.createAddMoneyOrder(amount);
      final data = order['data'];

      final options = {
        'key': data['key'],
        'amount': data['amount'], // already in paise from backend
        'currency': data['currency'] ?? 'INR',
        'order_id': data['order_id'],
        'name': 'Grahvarta',
        'description': 'Wallet Recharge',
        'prefill': {
          'contact': '',
          'email': '',
        },
        'theme': {'color': '#FF6B35'},
      };

      _razorpay.open(options);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString()), backgroundColor: context.clr.error),
      );
    }
  }

  Future<void> _purchasePlan(SubscriptionPlan plan) async {
    if (plan.price == 0) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: context.clr.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('Subscribe to ${plan.name}?', style: TextStyle(color: context.clr.txtPrimary)),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('₹${plan.price.toInt()}/month will be deducted from your wallet.', style: TextStyle(color: context.clr.txtSecondary)),
          const SizedBox(height: 8),
          Text('Wallet balance: ₹${_wallet?.balance.toStringAsFixed(0) ?? 0}', style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.caption)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text('Cancel', style: TextStyle(color: context.clr.txtMuted))),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Subscribe')),
        ],
      ),
    );

    if (confirm != true) return;
    try {
      await ApiService.purchaseSubscription(plan.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Subscribed to ${plan.name}!'), backgroundColor: context.clr.success));
        _loadData();
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString()), backgroundColor: context.clr.error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return Scaffold(
      appBar: AppBar(
        title: Text(s.walletAndPlans),
        actions: [
          TextButton.icon(
            onPressed: _showAddMoneySheet,
            icon: Icon(Icons.add, color: context.clr.accent),
            label: Text(s.addMoney, style: TextStyle(color: context.clr.accent, fontWeight: FontWeight.w600)),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: context.clr.accent,
          labelColor: context.clr.accent,
          unselectedLabelColor: context.clr.txtMuted,
          tabs: [Tab(text: s.wallet), Tab(text: s.transactions), Tab(text: 'Plans')],
        ),
      ),
      body: _isLoading
          ? const ShimmerSkeleton.detail()
          : TabBarView(controller: _tabController, children: [
              _buildWalletTab(),
              _buildTransactionsTab(),
              _buildPlansTab(),
            ]),
    );
  }

  Widget _buildWalletTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(children: [
        // Balance card
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [context.clr.surface, context.clr.card]),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: context.clr.accent.withValues(alpha: 0.3)),
          ),
          child: Column(children: [
            Text(context.s.availableBalance, style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.body)),
            const SizedBox(height: 8),
            Text('₹${_wallet?.balance.toStringAsFixed(2) ?? '0.00'}', style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.price, fontWeight: FontWeight.bold)),
            const SizedBox(height: 20),
            Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
              _statCol(context.s.totalAdded, '₹${_wallet?.totalAdded.toStringAsFixed(0) ?? 0}', context.clr.success),
              Container(height: 40, width: 1, color: context.clr.border),
              _statCol(context.s.totalSpent, '₹${_wallet?.totalSpent.toStringAsFixed(0) ?? 0}', context.clr.error),
            ]),
          ]),
        ),
        const SizedBox(height: 20),

        // Quick add
        Align(alignment: Alignment.centerLeft, child: Text(context.s.quickAdd, style: TextStyle(fontSize: AppFontSize.large, fontWeight: FontWeight.w600, color: context.clr.txtPrimary))),
        const SizedBox(height: 12),
        GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: 3,
          mainAxisSpacing: 10, crossAxisSpacing: 10,
          childAspectRatio: 2.5,
          children: _quickAmounts.map((amt) => GestureDetector(
            onTap: () => _processPayment(amt),
            child: Container(
              decoration: BoxDecoration(color: context.clr.card, borderRadius: BorderRadius.circular(12), border: Border.all(color: context.clr.border)),
              child: Center(child: Text('₹${amt.toInt()}', style: TextStyle(color: context.clr.accent, fontWeight: FontWeight.w600))),
            ),
          )).toList(),
        ),
        const SizedBox(height: 20),

        ElevatedButton.icon(
          onPressed: _showAddMoneySheet,
          icon: const Icon(Icons.add_circle_outline),
          label: Text(context.s.addCustomAmount),
          style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
        ),

        const SizedBox(height: 20),
        // Payment methods
        Align(alignment: Alignment.centerLeft, child: Text(context.s.acceptedPayments, style: TextStyle(fontSize: AppFontSize.body, color: context.clr.txtMuted))),
        const SizedBox(height: 10),
        Wrap(spacing: 8, children: ['UPI', 'Debit Card', 'Credit Card', 'Net Banking', 'Wallet'].map((m) => Chip(
          label: Text(m, style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.micro)),
          backgroundColor: context.clr.card,
          side: BorderSide(color: context.clr.border),
        )).toList()),
      ]),
    );
  }

  Widget _statCol(String label, String value, Color color) => Column(children: [
    Text(value, style: TextStyle(color: color, fontSize: AppFontSize.large, fontWeight: FontWeight.bold)),
    const SizedBox(height: 4),
    Text(label, style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.micro)),
  ]);

  Widget _buildTransactionsTab() {
    if (_transactions.isEmpty) {
      return  Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.receipt_long_outlined, color: context.clr.txtMuted, size: 48),
        SizedBox(height: 12),
        Text(context.s.noTransactions, style: TextStyle(color: context.clr.txtMuted)),
      ]));
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _transactions.length,
      itemBuilder: (_, i) {
        final tx = _transactions[i];
        final isCredit = tx.isCredit;
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: context.clr.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: context.clr.border)),
          child: Row(children: [
            Container(
              width: 44, height: 44,
              decoration: BoxDecoration(
                color: isCredit ? context.clr.success.withValues(alpha: 0.15) : context.clr.error.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: Icon(isCredit ? Icons.arrow_downward : Icons.arrow_upward, color: isCredit ? context.clr.success : context.clr.error, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tx.description, style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.secondary), maxLines: 2, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 3),
              Text(_formatDate(tx.createdAt), style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.micro)),
            ])),
            const SizedBox(width: 8),
            Text('${isCredit ? '+' : '-'}₹${tx.amount.toStringAsFixed(0)}', style: TextStyle(color: isCredit ? context.clr.success : context.clr.error, fontSize: AppFontSize.medium, fontWeight: FontWeight.bold)),
          ]),
        );
      },
    );
  }

  String _formatDate(String iso) {
    try {
      return DateFormat('MMM d, h:mm a').format(DateTime.parse(iso).toLocal());
    } catch (_) {
      return iso;
    }
  }

  Widget _buildPlansTab() {
    final planColors = [context.clr.txtMuted, const Color(0xFFC0C0C0), context.clr.accentAlt, context.clr.accent];
    final planIcons = ['⭐', '🥈', '🥇', '💎'];

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _plans.length,
      itemBuilder: (_, i) {
        final plan = _plans[i];
        final color = planColors[i % planColors.length];
        final isPopular = plan.name == 'Gold';

        return Stack(children: [
          Container(
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: context.clr.card,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: isPopular ? context.clr.accent : context.clr.border, width: isPopular ? 1.5 : 1),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Text(planIcons[i % planIcons.length], style: const TextStyle(fontSize: 24)),
                const SizedBox(width: 10),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(plan.name, style: TextStyle(fontSize: AppFontSize.subsection, fontWeight: FontWeight.bold, color: color)),
                  if (plan.price > 0)
                    Text('₹${plan.price.toInt()}/month', style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.secondary))
                  else
                    Text(context.s.freeForever, style: TextStyle(color: context.clr.success, fontSize: AppFontSize.secondary)),
                ])),
                if (plan.price > 0)
                  ElevatedButton(
                    onPressed: () => _purchasePlan(plan),
                    style: ElevatedButton.styleFrom(backgroundColor: color, minimumSize: const Size(80, 36), padding: EdgeInsets.zero),
                    child: Text(context.s.buyText, style: const TextStyle(fontSize: AppFontSize.secondary)),
                  ),
              ]),
              if (plan.freeMinutes > 0) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: context.clr.accent.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8)),
                  child: Text('${plan.freeMinutes} FREE minutes/month', style: TextStyle(color: context.clr.accent, fontSize: AppFontSize.micro, fontWeight: FontWeight.w600)),
                ),
              ],
              const SizedBox(height: 12),
              ...plan.features.map((f) => Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: Row(children: [
                  Icon(Icons.check_circle, color: color, size: 15),
                  const SizedBox(width: 8),
                  Text(f, style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.secondary)),
                ]),
              )),
            ]),
          ),
          if (isPopular)
            Positioned(top: 12, right: 28, child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(color: context.clr.accent, borderRadius: BorderRadius.circular(12)),
              child: const Text('Popular', style: TextStyle(color: Colors.white, fontSize: AppFontSize.micro, fontWeight: FontWeight.bold, letterSpacing: 1)),
            )),
        ]);
      },
    );
  }
}
