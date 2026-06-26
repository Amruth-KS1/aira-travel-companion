class FlightBooking {
  const FlightBooking({
    required this.flightNumber,
    required this.airline,
    required this.departureAirport,
    required this.arrivalAirport,
    required this.departureIata,
    required this.arrivalIata,
    required this.departureTime,
    required this.arrivalTime,
    required this.passengerName,
    required this.passengerEmail,
    required this.seatClass,
    required this.price,
  });

  final String flightNumber;
  final String airline;
  final String departureAirport;
  final String arrivalAirport;
  final String departureIata;
  final String arrivalIata;
  final DateTime departureTime;
  final DateTime arrivalTime;
  final String passengerName;
  final String passengerEmail;
  final String seatClass;
  final double price;
}
