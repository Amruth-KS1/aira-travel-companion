import 'hotel_place.dart';

class HotelBooking {
  const HotelBooking({
    required this.hotel,
    required this.checkInDate,
    required this.checkOutDate,
    required this.guestName,
    required this.guestEmail,
    required this.guestCount,
    required this.roomType,
    required this.price,
  });

  final HotelPlace hotel;
  final DateTime checkInDate;
  final DateTime checkOutDate;
  final String guestName;
  final String guestEmail;
  final int guestCount;
  final String roomType;
  final double price;
}
