class TransportBooking {
  const TransportBooking({
    required this.type,
    required this.operatorName,
    required this.departureLocation,
    required this.arrivalLocation,
    required this.departureTime,
    required this.arrivalTime,
    required this.passengerName,
    required this.passengerEmail,
    required this.price,
  });

  final String type;
  final String operatorName;
  final String departureLocation;
  final String arrivalLocation;
  final DateTime departureTime;
  final DateTime arrivalTime;
  final String passengerName;
  final String passengerEmail;
  final double price;
}
