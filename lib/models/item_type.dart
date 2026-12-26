/// What is being photographed. Picks the camera's guide shape and, on the
/// server, the folder it is filed in (`itemType` on POST /api/items).
/// Client, Dec 2026: chips and dip dots in a circle, plates and plate frames in
/// a rectangle, key rings either; the user can always switch the shape.
enum ItemType {
  chip('chip', 'Poker Chip', GuideShape.circle, hasBack: true),
  dipDot('dip-dot', 'Dip Dot', GuideShape.circle, hasBack: true),
  plate('plate', 'License Plate', GuideShape.rectangle),
  plateFrame('plate-frame', 'Plate Frame', GuideShape.rectangle),
  keyRing('key-ring', 'Key Ring', GuideShape.circle, hasBack: true),
  other('other', 'Other', GuideShape.circle, hasBack: true);

  const ItemType(this.api, this.label, this.shape, {this.hasBack = false});

  final String api;
  final String label;
  final GuideShape shape;

  /// Whether the camera asks for the other side too (it can be skipped).
  final bool hasBack;
}

enum GuideShape { circle, rectangle }
