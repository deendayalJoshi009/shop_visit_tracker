/// The result recorded by an agent after visiting a shop.
enum VisitOutcome {
  orderPlaced('Order Placed'),
  followUpNeeded('Follow-up Needed'),
  notInterested('Not Interested'),
  shopClosed('Shop Closed');

  const VisitOutcome(this.label);
  final String label;
}
