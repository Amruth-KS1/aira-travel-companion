import 'activity_item.dart';
import 'flight_booking.dart';
import 'hotel_booking.dart';
import 'hotel_place.dart';
import 'transport_booking.dart';

class Itinerary {
  const Itinerary({
    this.destination,
    this.startDate,
    this.endDate,
    this.hotel,
    this.isManualDates = false,
    this.bookedFlights = const [],
    this.bookedHotels = const [],
    this.bookedTransports = const [],
    this.activities = const [],
  });

  final String? destination;
  final DateTime? startDate;
  final DateTime? endDate;
  final HotelPlace? hotel; // Legacy, but keep for compatibility or reference
  final bool isManualDates;
  final List<FlightBooking> bookedFlights;
  final List<HotelBooking> bookedHotels;
  final List<TransportBooking> bookedTransports;
  final List<ActivityItem> activities;

  Itinerary copyWith({
    String? destination,
    DateTime? startDate,
    DateTime? endDate,
    HotelPlace? hotel,
    bool clearHotel = false,
    bool? isManualDates,
    List<FlightBooking>? bookedFlights,
    List<HotelBooking>? bookedHotels,
    List<TransportBooking>? bookedTransports,
    List<ActivityItem>? activities,
  }) {
    return Itinerary(
      destination: destination ?? this.destination,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      hotel: clearHotel ? null : hotel ?? this.hotel,
      isManualDates: isManualDates ?? this.isManualDates,
      bookedFlights: bookedFlights ?? this.bookedFlights,
      bookedHotels: bookedHotels ?? this.bookedHotels,
      bookedTransports: bookedTransports ?? this.bookedTransports,
      activities: activities ?? this.activities,
    );
  }

  /// Sets manual dates and marks [isManualDates] as true.
  Itinerary setManualDates(DateTime start, DateTime end) {
    // If we already have flights, check if we need to widen the manual dates to include flights
    DateTime finalStart = start;
    DateTime finalEnd = end;

    for (final flight in bookedFlights) {
      if (flight.departureTime.isBefore(finalStart)) {
        finalStart = flight.departureTime;
      }
      if (flight.arrivalTime.isAfter(finalEnd)) {
        finalEnd = flight.arrivalTime;
      }
    }

    return copyWith(
      startDate: finalStart,
      endDate: finalEnd,
      isManualDates: true,
    );
  }

  /// Adds a flight and updates dates based on priorities:
  /// - If [isManualDates] is true, we widen the range to include the flight if it is outside.
  /// - If [isManualDates] is false, we set the dates based on the flight range.
  Itinerary addFlight(FlightBooking flight) {
    final updatedFlights = List<FlightBooking>.from(bookedFlights)..add(flight);
    
    DateTime? newStart = startDate;
    DateTime? newEnd = endDate;

    if (isManualDates) {
      // Manual dates take priority, but must include flight dates
      if (newStart == null || flight.departureTime.isBefore(newStart)) {
        newStart = flight.departureTime;
      }
      if (newEnd == null || flight.arrivalTime.isAfter(newEnd)) {
        newEnd = flight.arrivalTime;
      }
    } else {
      // No manual dates, take flight dates as itinerary dates
      newStart = flight.departureTime;
      newEnd = flight.arrivalTime;

      // If there are multiple flights, take the overall boundary
      for (final f in updatedFlights) {
        if (f.departureTime.isBefore(newStart!)) {
          newStart = f.departureTime;
        }
        if (f.arrivalTime.isAfter(newEnd!)) {
          newEnd = f.arrivalTime;
        }
      }
    }

    return copyWith(
      bookedFlights: updatedFlights,
      startDate: newStart,
      endDate: newEnd,
    );
  }

  /// Removes a flight and updates dates accordingly.
  Itinerary removeFlight(FlightBooking flight) {
    final updatedFlights = List<FlightBooking>.from(bookedFlights)..remove(flight);
    
    DateTime? newStart = startDate;
    DateTime? newEnd = endDate;

    if (!isManualDates) {
      if (updatedFlights.isEmpty) {
        newStart = null;
        newEnd = null;
      } else {
        newStart = updatedFlights.first.departureTime;
        newEnd = updatedFlights.first.arrivalTime;
        for (final f in updatedFlights) {
          if (f.departureTime.isBefore(newStart!)) {
            newStart = f.departureTime;
          }
          if (f.arrivalTime.isAfter(newEnd!)) {
            newEnd = f.arrivalTime;
          }
        }
      }
    }

    return copyWith(
      bookedFlights: updatedFlights,
      startDate: newStart,
      endDate: newEnd,
    );
  }

  Itinerary addHotelBooking(HotelBooking booking) {
    final updatedHotels = List<HotelBooking>.from(bookedHotels)..add(booking);
    return copyWith(
      bookedHotels: updatedHotels,
      // If we don't have destination set, we can update it from the booked hotel city/country
      destination: destination ?? booking.hotel.city ?? booking.hotel.name,
    );
  }

  Itinerary removeHotelBooking(HotelBooking booking) {
    final updatedHotels = List<HotelBooking>.from(bookedHotels)..remove(booking);
    return copyWith(bookedHotels: updatedHotels);
  }

  Itinerary addTransportBooking(TransportBooking booking) {
    final updatedTransports = List<TransportBooking>.from(bookedTransports)..add(booking);
    return copyWith(bookedTransports: updatedTransports);
  }

  Itinerary removeTransportBooking(TransportBooking booking) {
    final updatedTransports = List<TransportBooking>.from(bookedTransports)..remove(booking);
    return copyWith(bookedTransports: updatedTransports);
  }

  Itinerary addActivity(ActivityItem activity) {
    final updatedActivities = List<ActivityItem>.from(activities)..add(activity);
    // Sort activities by start time
    updatedActivities.sort((a, b) => a.startTime.compareTo(b.startTime));
    return copyWith(activities: updatedActivities);
  }

  Itinerary removeActivity(ActivityItem activity) {
    final updatedActivities = List<ActivityItem>.from(activities)..remove(activity);
    return copyWith(activities: updatedActivities);
  }
}
