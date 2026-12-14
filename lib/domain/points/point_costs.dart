/// What each paid action costs, and what a new wallet starts with. The UI's
/// cost chips and the help texts state these numbers; change them together.
abstract final class PointCosts {
  /// A new user's first balance.
  static const int startingBalance = 1000;

  /// Making a friend from an X profile, saving included.
  static const int xImport = 100;

  /// Making a friend by hand.
  static const int createFriend = 50;

  /// One friend reply in a chat.
  static const int chatReply = 10;
}
