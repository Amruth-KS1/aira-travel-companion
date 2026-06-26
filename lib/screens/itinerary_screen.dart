import 'dart:async';
import 'dart:io';
import 'package:flutter/material';
import 'package:flutter/services.dart';

import '../models/activity_item.dart';
import '../models/flight_booking.dart';
import '../models/hotel_booking.dart';
import '../models/hotel_place.dart';
import '../models/itinerary.dart';
import '../models/transport_booking.dart';
import '../services/aviationstack_service.dart';
import '../services/geoapify_service.dart';

class ItineraryScreen extends StatefulWidget {
  const ItineraryScreen({super.key});

  @override
  State<ItineraryScreen> createState() => _ItineraryScreenState();
}

class _ItineraryScreenState extends State<ItineraryScreen> with SingleTickerProviderStateMixin {
  Itinerary _itinerary = const Itinerary();
  int _currentTab = 0;

  // Time simulation state
  bool _useMockTime = false;
  DateTime _mockTime = DateTime(2026, 6, 25, 15, 0); // Default simulation time: June 25, 2026, 3:00 PM
  Timer? _reminderTimer;
  String? _reminderMessage;

  // Pre-selected dates for booking a hotel from the timeline
  DateTime? _preselectedHotelCheckIn;
  DateTime? _preselectedHotelCheckOut;

  // Popup warning reminder state tracking
  bool _isShowingAlert = false;
  final Set<String> _dismissedActivityAlerts = {};

  // Flight search services
  final AviationstackService _flightService = AviationstackService();
  final GeoapifyService _hotelService = GeoapifyService();

  @override
  void initState() {
    super.initState();
    // Pre-populate some activities on June 25, 2026 for demonstration
    final baseDate = DateTime(2026, 6, 25);
    _itinerary = _itinerary.copyWith(
      destination: 'Tokyo, Japan',
      activities: [
        ActivityItem(
          id: '1',
          name: 'Relax at Odaiba Beach',
          startTime: baseDate.add(const Duration(hours: 13, minutes: 0)), // 1:00 PM
          durationMinutes: 120, // Ends at 3:00 PM
          location: 'Odaiba Marine Park, Tokyo',
          notes: 'Bring sunscreen and towels.',
        ),
        ActivityItem(
          id: '2',
          name: 'Sushi Dinner at Sukiyabashi Jiro',
          startTime: baseDate.add(const Duration(hours: 15, minutes: 30)), // 3:30 PM
          durationMinutes: 90, // Ends at 5:00 PM
          location: 'Ginza, Tokyo',
          notes: 'Reservation under John Doe.',
        ),
        ActivityItem(
          id: '3',
          name: 'Shibuya Crossing & Night Sightseeing',
          startTime: baseDate.add(const Duration(hours: 18, minutes: 0)), // 6:00 PM
          durationMinutes: 180, // Ends at 9:00 PM
          location: 'Shibuya, Tokyo',
          notes: 'Best view from Mag\'s Park rooftop.',
        ),
      ],
    );

    // Initialize timer for reminders
    _reminderTimer = Timer.periodic(const Duration(seconds: 5), (timer) {
      _checkReminders();
    });
    // Check reminders immediately on start
    _checkReminders();
  }

  @override
  void dispose() {
    _reminderTimer?.cancel();
    _flightService.dispose();
    _hotelService.dispose();
    super.dispose();
  }

  DateTime get currentEffectiveTime => _useMockTime ? _mockTime : DateTime.now();

  void _checkReminders() {
    final now = currentEffectiveTime;
    ActivityItem? current;
    ActivityItem? next;

    // Find current active activity
    for (final act in _itinerary.activities) {
      if (act.isActiveAt(now)) {
        current = act;
        break;
      }
    }

    // Find next activity starting in the future
    for (final act in _itinerary.activities) {
      if (act.startTime.isAfter(now)) {
        if (next == null || act.startTime.isBefore(next.startTime)) {
          next = act;
        }
      }
    }

    String? message;
    if (current != null) {
      final remaining = current.endTime.difference(now).inMinutes;
      if (current.isEndingSoon(now)) {
        if (next != null) {
          message = '⚠️ Time is up for "${current.name}" (ends in $remaining mins). You should start traveling to your next destination: "${next.name}" starting at ${_formatTime(next.startTime)}.';
        } else {
          message = '⚠️ Wrapping up! "${current.name}" ends in $remaining mins.';
        }
      }
    } else if (next != null) {
      final startsIn = next.startTime.difference(now).inMinutes;
      if (startsIn <= 30) {
        message = '✈️ Transit reminder: You should head to "${next.name}" soon. It starts in $startsIn mins at ${_formatTime(next.startTime)}.';
      }
    }

    // Exceeded time slots check
    if (!_isShowingAlert) {
      for (final act in _itinerary.activities) {
        if (now.isAfter(act.endTime) && now.isBefore(act.endTime.add(const Duration(minutes: 30)))) {
          if (!_dismissedActivityAlerts.contains(act.id)) {
            _isShowingAlert = true;
            _dismissedActivityAlerts.add(act.id);
            
            ActivityItem? nextAct;
            for (final a in _itinerary.activities) {
              if (a.startTime.isAfter(act.endTime)) {
                if (nextAct == null || a.startTime.isBefore(nextAct.startTime)) {
                  nextAct = a;
                }
              }
            }

            final nextStr = nextAct != null 
                ? '\n\nNext Destination: "${nextAct.name}" starting at ${_formatTime(nextAct.startTime)}.'
                : '';

            Future.microtask(() {
              if (!mounted) return;
              showDialog(
                context: context,
                barrierDismissible: false,
                builder: (context) {
                  return AlertDialog(
                    title: const Row(
                      children: [
                        Icon(Icons.warning_amber_rounded, color: Colors.orange, size: 28),
                        SizedBox(width: 10),
                        Text('Time Limit Exceeded'),
                      ],
                    ),
                    content: Text(
                      'You have exceeded the time slot allotted for "${act.name}". Please complete this activity. You have to leave now to visit your next destination.$nextStr'
                    ),
                    actions: [
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0E7C86),
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () {
                          Navigator.of(context).pop();
                          _isShowingAlert = false;
                        },
                        child: const Text('OK'),
                      ),
                    ],
                  );
                },
              );
            });
            break;
          }
        }
      }
    }

    if (mounted) {
      setState(() {
        _reminderMessage = message;
      });
    }
  }

  String _formatTime(DateTime dt) {
    final hour = dt.hour.toString().padLeft(2, '0');
    final minute = dt.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  String _formatDate(DateTime dt) {
    final months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${months[dt.month - 1]} ${dt.day}, ${dt.year}';
  }

  String _formatFullDate(DateTime dt) {
    final weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    final months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${weekdays[dt.weekday - 1]}, ${months[dt.month - 1]} ${dt.day}, ${dt.year}';
  }

  bool _hasHotelForDate(DateTime date) {
    final dayOnly = DateTime(date.year, date.month, date.day);
    for (final hotel in _itinerary.bookedHotels) {
      final inDay = DateTime(hotel.checkInDate.year, hotel.checkInDate.month, hotel.checkInDate.day);
      final outDay = DateTime(hotel.checkOutDate.year, hotel.checkOutDate.month, hotel.checkOutDate.day);
      if (inDay == outDay) {
        if (dayOnly.isAtSameMomentAs(inDay)) return true;
      } else {
        if ((dayOnly.isAfter(inDay) || dayOnly.isAtSameMomentAs(inDay)) &&
            dayOnly.isBefore(outDay)) {
          return true;
        }
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF3F7F8),
      appBar: AppBar(
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFF0E7C86), Color(0xFF095A62)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
        ),
        title: Row(
          children: [
            const Icon(Icons.travel_explore_rounded, color: Colors.white, size: 28),
            const SizedBox(width: 8),
            Text(
              _currentTab == 0 ? 'Travel Companion' : (_currentTab == 1 ? 'Search Flights' : (_currentTab == 2 ? 'Find Lodging' : 'Transport')),
              style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Share Itinerary (HTML)',
            icon: const Icon(Icons.share_rounded, color: Colors.white),
            onPressed: _showShareItineraryDialog,
          ),
          IconButton(
            tooltip: 'Simulate Time',
            icon: Icon(Icons.more_time_rounded, color: _useMockTime ? Colors.amberAccent : Colors.white),
            onPressed: _showTimeSimulatorDialog,
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (_reminderMessage != null) _buildLiveReminderBanner(),
            Expanded(child: _buildCurrentTabContent()),
          ],
        ),
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.06),
              blurRadius: 10,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: BottomNavigationBar(
          currentIndex: _currentTab,
          onTap: (index) {
            setState(() {
              _currentTab = index;
            });
          },
          type: BottomNavigationBarType.fixed,
          selectedItemColor: const Color(0xFF0E7C86),
          unselectedItemColor: Colors.grey[600],
          selectedLabelStyle: const TextStyle(fontWeight: FontWeight.bold),
          items: const [
            BottomNavigationBarItem(
              icon: Icon(Icons.dashboard_outlined),
              activeIcon: Icon(Icons.dashboard_rounded),
              label: 'Dashboard',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.flight_takeoff_outlined),
              activeIcon: Icon(Icons.flight_takeoff_rounded),
              label: 'Flights',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.hotel_outlined),
              activeIcon: Icon(Icons.hotel_rounded),
              label: 'Hotels',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.directions_bus_outlined),
              activeIcon: Icon(Icons.directions_bus_rounded),
              label: 'Transport',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLiveReminderBanner() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [Colors.red[850]!, Colors.red[700]!],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.red.withOpacity(0.3),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 2),
              child: Icon(Icons.notification_important_rounded, color: Colors.white, size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'LIVE TRAVEL ALERT',
                    style: TextStyle(
                      color: Colors.white70,
                      fontWeight: FontWeight.bold,
                      fontSize: 11,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _reminderMessage!,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      height: 1.35,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCurrentTabContent() {
    switch (_currentTab) {
      case 0:
        return _buildDashboardTab();
      case 1:
        return _buildFlightsTab();
      case 2:
        return _buildHotelsTab();
      case 3:
        return _buildTransportTab();
      default:
        return const SizedBox.shrink();
    }
  }

  // ==================== DASHBOARD TAB ====================
  Widget _buildDashboardTab() {
    final hasDestination = _itinerary.destination != null && _itinerary.destination!.isNotEmpty;
    final dateStr = (_itinerary.startDate != null && _itinerary.endDate != null)
        ? '${_formatDate(_itinerary.startDate!)} - ${_formatDate(_itinerary.endDate!)}'
        : 'Select trip dates';

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Trip Card
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF0E7C86), Color(0xFF08545C)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF0E7C86).withOpacity(0.2),
                blurRadius: 15,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'CURRENT ITINERARY',
                          style: TextStyle(
                            color: Colors.white60,
                            fontWeight: FontWeight.bold,
                            fontSize: 10,
                            letterSpacing: 1.5,
                          ),
                        ),
                        const SizedBox(height: 4),
                        GestureDetector(
                          onTap: _showEditDestinationDialog,
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  hasDestination ? _itinerary.destination! : 'Set Destination',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 22,
                                    fontWeight: FontWeight.bold,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                              const Icon(Icons.edit_location_alt_rounded, color: Colors.white70, size: 20),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const Divider(color: Colors.white24, height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: _selectManualDateRange,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.calendar_today_rounded, color: Colors.white70, size: 14),
                              const SizedBox(width: 6),
                              Text(
                                dateStr,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.15),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              _itinerary.isManualDates ? '📅 Manual Priority Dates' : '✈️ Flight-sourced Dates',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      foregroundColor: const Color(0xFF0E7C86),
                      backgroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ),
                    icon: const Icon(Icons.date_range_rounded, size: 16),
                    label: const Text('Change Dates', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                    onPressed: _selectManualDateRange,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // Time Indicator Widget
        if (_useMockTime)
          Container(
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(bottom: 20),
            decoration: BoxDecoration(
              color: Colors.amber.shade50,
              border: Border.all(color: Colors.amber.shade300),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(Icons.warning_amber_rounded, color: Colors.orange),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Simulated Time Active: ${_formatDate(_mockTime)} at ${_formatTime(_mockTime)}',
                    style: TextStyle(
                      color: Colors.amber.shade900,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    setState(() {
                      _useMockTime = false;
                      _checkReminders();
                    });
                  },
                  child: const Text('Reset'),
                )
              ],
            ),
          ),

        // Activities Section
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Timeline & Activities',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: Colors.grey[800],
                  ),
            ),
            TextButton.icon(
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Add Activity'),
              onPressed: _showAddActivityDialog,
            ),
          ],
        ),
        const SizedBox(height: 8),
        _buildActivitiesTimeline(),
        const SizedBox(height: 24),

        // Booked Items Accordion
        Text(
          'My Bookings',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: Colors.grey[800],
              ),
        ),
        const SizedBox(height: 8),
        _buildBookedSection(),
      ],
    );
  }

  Widget _buildActivitiesTimeline() {
    if (_itinerary.activities.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.grey[200]!),
        ),
        child: Column(
          children: [
            Icon(Icons.event_note_outlined, size: 40, color: Colors.grey[400]),
            const SizedBox(height: 10),
            const Text(
              'No activities planned yet.',
              style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            const Text(
              'Add activities to get travel alerts on your mobile!',
              style: TextStyle(color: Colors.grey, fontSize: 12),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    // Group activities by date
    final Map<DateTime, List<ActivityItem>> grouped = {};
    for (final act in _itinerary.activities) {
      final date = DateTime(act.startTime.year, act.startTime.month, act.startTime.day);
      grouped.putIfAbsent(date, () => []).add(act);
    }

    final sortedDates = grouped.keys.toList()..sort();

    return Column(
      children: sortedDates.map((date) {
        final acts = grouped[date]!;
        final hasHotel = _hasHotelForDate(date);
        
        return Card(
          margin: const EdgeInsets.only(bottom: 16),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: Colors.grey[200]!),
          ),
          color: Colors.white,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Day Header
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: const BoxDecoration(
                  color: Color(0xFFF8FAFB),
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(15),
                    topRight: Radius.circular(15),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _formatFullDate(date),
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: Color(0xFF0E7C86),
                      ),
                    ),
                    Icon(Icons.calendar_month_rounded, color: Colors.grey[400], size: 18),
                  ],
                ),
              ),
              const Divider(height: 1, color: Color(0xFFEDF1F3)),
              
              // Activities List
              ...acts.map((act) {
                final now = currentEffectiveTime;
                final isActive = act.isActiveAt(now);
                final isEnding = act.isEndingSoon(now);

                Color timeColor = Colors.grey[750]!;
                Color cardColor = Colors.white;
                Color dotColor = const Color(0xFF0E7C86);
                if (isActive) {
                  cardColor = const Color(0xFFF0F9FA);
                  dotColor = Colors.green;
                  timeColor = const Color(0xFF0E7C86);
                }
                if (isEnding) {
                  cardColor = Colors.red.shade50;
                  dotColor = Colors.red;
                  timeColor = Colors.red.shade800;
                }

                return Container(
                  color: cardColor,
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Column(
                        children: [
                          Container(
                            width: 12,
                            height: 12,
                            decoration: BoxDecoration(
                              color: dotColor,
                              shape: BoxShape.circle,
                              boxShadow: isActive
                                  ? [
                                      BoxShadow(
                                        color: dotColor.withOpacity(0.4),
                                        blurRadius: 6,
                                        spreadRadius: 2,
                                      )
                                    ]
                                  : null,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _formatTime(act.startTime),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: timeColor,
                            ),
                          ),
                          Text(
                            '${act.durationMinutes}m',
                            style: TextStyle(fontSize: 10, color: Colors.grey[600]),
                          )
                        ],
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    act.name,
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                      color: isActive ? const Color(0xFF0E7C86) : Colors.black87,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline_rounded, size: 18, color: Colors.grey),
                                  onPressed: () {
                                    setState(() {
                                      _itinerary = _itinerary.removeActivity(act);
                                      _checkReminders();
                                    });
                                  },
                                ),
                              ],
                            ),
                            Row(
                              children: [
                                const Icon(Icons.location_on_outlined, size: 14, color: Colors.grey),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    act.location,
                                    style: TextStyle(color: Colors.grey[600], fontSize: 13),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                            if (act.notes != null && act.notes!.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: Colors.grey[50],
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  act.notes!,
                                  style: TextStyle(color: Colors.grey[600], fontSize: 12, fontStyle: FontStyle.italic),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              }),
              
              // Hotel Status Banner at the bottom of each Day
              const Divider(height: 1, color: Color(0xFFEDF1F3)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: hasHotel ? const Color(0xFFF2FAF6) : const Color(0xFFFFF6F5),
                  borderRadius: const BorderRadius.only(
                    bottomLeft: Radius.circular(15),
                    bottomRight: Radius.circular(15),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(
                          hasHotel ? Icons.hotel_rounded : Icons.hotel_outlined,
                          size: 16,
                          color: hasHotel ? Colors.green[700] : Colors.red[700],
                        ),
                        const SizedBox(width: 8),
                        Text(
                          hasHotel ? 'Lodging booked for this night' : 'No lodging booked for this day',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: hasHotel ? Colors.green[800] : Colors.red[850],
                          ),
                        ),
                      ],
                    ),
                    if (!hasHotel)
                      TextButton(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          foregroundColor: Colors.red[900],
                          backgroundColor: Colors.red[100]!.withOpacity(0.5),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                        ),
                        onPressed: () {
                          setState(() {
                            _preselectedHotelCheckIn = date;
                            _preselectedHotelCheckOut = date.add(const Duration(days: 1));
                            _currentTab = 2; // Switch to Hotels Tab
                          });
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Searching hotels for check-in: ${_formatDate(date)}'),
                              duration: const Duration(seconds: 2),
                            ),
                          );
                        },
                        child: const Text(
                          'Book Hotel',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildBookedSection() {
    final flightsCount = _itinerary.bookedFlights.length;
    final hotelsCount = _itinerary.bookedHotels.length;
    final transportsCount = _itinerary.bookedTransports.length;

    return Column(
      children: [
        _buildAccordionTile(
          icon: Icons.flight_takeoff_rounded,
          title: 'Booked Flights ($flightsCount)',
          subtitle: flightsCount > 0
              ? 'First flight: ${_itinerary.bookedFlights.first.flightNumber}'
              : 'No flights booked',
          color: const Color(0xFF2C3E50),
          children: _itinerary.bookedFlights.map((flight) {
            return ListTile(
              title: Text('${flight.airline} (${flight.flightNumber})'),
              subtitle: Text(
                '${flight.departureAirport} (${flight.departureIata}) ➔ ${flight.arrivalAirport} (${flight.arrivalIata})\nDeparts: ${_formatDate(flight.departureTime)} ${_formatTime(flight.departureTime)}',
              ),
              isThreeLine: true,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '\$${flight.price.toStringAsFixed(0)}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  IconButton(
                    icon: const Icon(Icons.cancel_outlined, color: Colors.redAccent),
                    onPressed: () {
                      setState(() {
                        _itinerary = _itinerary.removeFlight(flight);
                        _checkReminders();
                      });
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Flight booking cancelled.')),
                      );
                    },
                  ),
                ],
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 10),
        _buildAccordionTile(
          icon: Icons.hotel_rounded,
          title: 'Booked Hotels ($hotelsCount)',
          subtitle: hotelsCount > 0
              ? 'Stay: ${_itinerary.bookedHotels.first.hotel.name}'
              : 'No hotel booked',
          color: const Color(0xFF16A085),
          children: _itinerary.bookedHotels.map((hotel) {
            return ListTile(
              title: Text(hotel.hotel.name),
              subtitle: Text(
                '${hotel.hotel.formattedAddress}\nCheck-in: ${_formatDate(hotel.checkInDate)} | Check-out: ${_formatDate(hotel.checkOutDate)}',
              ),
              isThreeLine: true,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '\$${hotel.price.toStringAsFixed(0)}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  IconButton(
                    icon: const Icon(Icons.cancel_outlined, color: Colors.redAccent),
                    onPressed: () {
                      setState(() {
                        _itinerary = _itinerary.removeHotelBooking(hotel);
                      });
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Hotel booking cancelled.')),
                      );
                    },
                  ),
                ],
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 10),
        _buildAccordionTile(
          icon: Icons.directions_bus_rounded,
          title: 'Other Transport ($transportsCount)',
          subtitle: transportsCount > 0
              ? 'Next transit: ${_itinerary.bookedTransports.first.operatorName}'
              : 'No transport booked',
          color: const Color(0xFFD35400),
          children: _itinerary.bookedTransports.map((trans) {
            return ListTile(
              title: Text('${trans.type} - ${trans.operatorName}'),
              subtitle: Text(
                'Route: ${trans.departureLocation} ➔ ${trans.arrivalLocation}\nDeparture: ${_formatDate(trans.departureTime)} at ${_formatTime(trans.departureTime)}',
              ),
              isThreeLine: true,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '\$${trans.price.toStringAsFixed(0)}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  IconButton(
                    icon: const Icon(Icons.cancel_outlined, color: Colors.redAccent),
                    onPressed: () {
                      setState(() {
                        _itinerary = _itinerary.removeTransportBooking(trans);
                      });
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Transport booking cancelled.')),
                      );
                    },
                  ),
                ],
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildAccordionTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required List<Widget> children,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey[200]!),
      ),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        leading: CircleAvatar(
          backgroundColor: color.withOpacity(0.1),
          foregroundColor: color,
          child: Icon(icon),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(subtitle, style: TextStyle(color: Colors.grey[600], fontSize: 12)),
        shape: const Border(),
        children: children.isEmpty
            ? [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text('No entries found.', style: TextStyle(color: Colors.grey[500], fontStyle: FontStyle.italic)),
                )
              ]
            : children,
      ),
    );
  }

  // ==================== FLIGHTS TAB ====================
  final TextEditingController _flightSearchController = TextEditingController();
  List<AviationstackFlight> _flightResults = [];
  bool _searchingFlights = false;
  String? _flightError;

  Widget _buildFlightsTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Find Flights via Aviationstack API',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _flightSearchController,
                      decoration: const InputDecoration(
                        labelText: 'Flight No. (e.g. NH820) or Airport (e.g. HND)',
                        hintText: 'Enter search query',
                        prefixIcon: Icon(Icons.flight_rounded),
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0E7C86),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
                    ),
                    onPressed: _performFlightSearch,
                    child: const Text('Search'),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (_searchingFlights)
          const Expanded(
            child: Center(
              child: CircularProgressIndicator(),
            ),
          )
        else if (_flightError != null)
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.error_outline_rounded, color: Colors.red, size: 48),
                    const SizedBox(height: 12),
                    Text(_flightError!, textAlign: TextAlign.center),
                  ],
                ),
              ),
            ),
          )
        else if (_flightResults.isEmpty)
          Expanded(
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.flight_rounded, size: 64, color: Colors.grey[300]),
                  const SizedBox(height: 12),
                  const Text('Enter flight search parameters.', style: TextStyle(color: Colors.grey)),
                  const Text('Examples: "NH820", "AA1008", "HND"', style: TextStyle(color: Colors.grey, fontSize: 12)),
                ],
              ),
            ),
          )
        else
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _flightResults.length,
              itemBuilder: (context, index) {
                final flight = _flightResults[index];
                return _buildFlightResultCard(flight);
              },
            ),
          ),
      ],
    );
  }

  Widget _buildFlightResultCard(AviationstackFlight flight) {
    final depTime = _formatTime(flight.departureTime);
    final arrTime = _formatTime(flight.arrivalTime);
    final depDate = _formatDate(flight.departureTime);
    final arrDate = _formatDate(flight.arrivalTime);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      flight.airline,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                    Text(
                      'Flight ${flight.flightNumber}',
                      style: TextStyle(color: Colors.grey[600], fontSize: 12),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.green.shade50,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    flight.status.toUpperCase(),
                    style: TextStyle(color: Colors.green.shade800, fontWeight: FontWeight.bold, fontSize: 10),
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        flight.departureIata,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
                      ),
                      Text(
                        flight.departureAirport,
                        style: TextStyle(color: Colors.grey[600], fontSize: 11),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$depDate at $depTime',
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.flight_takeoff_rounded, color: Colors.grey[400]),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        flight.arrivalIata,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
                      ),
                      Text(
                        flight.arrivalAirport,
                        style: TextStyle(color: Colors.grey[600], fontSize: 11),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$arrDate at $arrTime',
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  '\$195.00',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Color(0xFF0E7C86)),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0E7C86),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () => _showBookFlightDialog(flight),
                  child: const Text('Book Flight'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _performFlightSearch() async {
    final query = _flightSearchController.text.trim();
    if (query.isEmpty) return;

    setState(() {
      _searchingFlights = true;
      _flightError = null;
      _flightResults = [];
    });

    try {
      final results = await _flightService.searchFlights(query);
      setState(() {
        _flightResults = results;
        _searchingFlights = false;
      });
      if (results.isEmpty) {
        setState(() {
          _flightError = 'No flights found for "$query".';
        });
      }
    } catch (e) {
      setState(() {
        _flightError = e.toString();
        _searchingFlights = false;
      });
    }
  }

  void _showBookFlightDialog(AviationstackFlight flight) {
    final nameController = TextEditingController();
    final emailController = TextEditingController();
    String seatClass = 'Economy';

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setStateBuilder) {
            return AlertDialog(
              title: const Text('Book Flight Details'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('${flight.airline} (${flight.flightNumber})'),
                      subtitle: Text('${flight.departureIata} ➔ ${flight.arrivalIata}'),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: nameController,
                      decoration: const InputDecoration(
                        labelText: 'Passenger Full Name',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: emailController,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                        labelText: 'Passenger Email',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: seatClass,
                      decoration: const InputDecoration(
                        labelText: 'Seat Class',
                        border: OutlineInputBorder(),
                      ),
                      items: ['Economy', 'Premium Economy', 'Business', 'First Class']
                          .map((val) => DropdownMenuItem(value: val, child: Text(val)))
                          .toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setStateBuilder(() {
                            seatClass = val;
                          });
                        }
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0E7C86),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () {
                    final name = nameController.text.trim();
                    final email = emailController.text.trim();
                    if (name.isEmpty || email.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Please fill out all booking details.')),
                      );
                      return;
                    }

                    // Save flight booking
                    final booking = FlightBooking(
                      flightNumber: flight.flightNumber,
                      airline: flight.airline,
                      departureAirport: flight.departureAirport,
                      arrivalAirport: flight.arrivalAirport,
                      departureIata: flight.departureIata,
                      arrivalIata: flight.arrivalIata,
                      departureTime: flight.departureTime,
                      arrivalTime: flight.arrivalTime,
                      passengerName: name,
                      passengerEmail: email,
                      seatClass: seatClass,
                      price: 195.0,
                    );

                    setState(() {
                      _itinerary = _itinerary.addFlight(booking);
                      _checkReminders();
                    });

                    Navigator.of(context).pop();
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Flight ${flight.flightNumber} successfully booked!')),
                    );
                    setState(() {
                      _currentTab = 0; // Switch to dashboard
                    });
                  },
                  child: const Text('Confirm Booking'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // ==================== HOTELS TAB ====================
  final TextEditingController _hotelSearchController = TextEditingController();
  List<HotelPlace> _hotelResults = [];
  bool _searchingHotels = false;
  String? _hotelError;

  Widget _buildHotelsTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Find Lodging via Geoapify API',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _hotelSearchController,
                      decoration: const InputDecoration(
                        labelText: 'City or Hotel (e.g. Kyoto hotels)',
                        hintText: 'Enter search term',
                        prefixIcon: Icon(Icons.hotel_rounded),
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0E7C86),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
                    ),
                    onPressed: _performHotelSearch,
                    child: const Text('Search'),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (_searchingHotels)
          const Expanded(
            child: Center(
              child: CircularProgressIndicator(),
            ),
          )
        else if (_hotelError != null)
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(_hotelError!, textAlign: TextAlign.center),
              ),
            ),
          )
        else if (_hotelResults.isEmpty)
          Expanded(
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.hotel_rounded, size: 64, color: Colors.grey[300]),
                  const SizedBox(height: 12),
                  const Text('Enter search parameters.', style: TextStyle(color: Colors.grey)),
                  const Text('Example: "Grand Hyatt Tokyo", "Hotel Kyoto"', style: TextStyle(color: Colors.grey, fontSize: 12)),
                ],
              ),
            ),
          )
        else
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _hotelResults.length,
              itemBuilder: (context, index) {
                final hotel = _hotelResults[index];
                return _buildHotelResultCard(hotel);
              },
            ),
          ),
      ],
    );
  }

  Widget _buildHotelResultCard(HotelPlace hotel) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              hotel.name,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                const Icon(Icons.location_on_outlined, color: Colors.grey, size: 16),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    hotel.formattedAddress,
                    style: TextStyle(color: Colors.grey[600], fontSize: 13),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Location: ${hotel.city ?? ''} ${hotel.country ?? ''}',
              style: TextStyle(color: Colors.grey[800], fontSize: 12, fontWeight: FontWeight.w500),
            ),
            const Divider(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  '\$140.00 / night',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF0E7C86)),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0E7C86),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () => _showBookHotelDialog(hotel),
                  child: const Text('Book Hotel'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _performHotelSearch() async {
    final query = _hotelSearchController.text.trim();
    if (query.length < 2) return;

    setState(() {
      _searchingHotels = true;
      _hotelError = null;
      _hotelResults = [];
    });

    try {
      final results = await _hotelService.searchHotels(query);
      setState(() {
        _hotelResults = results;
        _searchingHotels = false;
      });
      if (results.isEmpty) {
        setState(() {
          _hotelError = 'No hotels found matching "$query".';
        });
      }
    } catch (e) {
      setState(() {
        _hotelError = e.toString();
        _searchingHotels = false;
      });
    }
  }

  void _showBookHotelDialog(HotelPlace hotel) {
    final nameController = TextEditingController();
    final emailController = TextEditingController();
    int guestCount = 2;
    String roomType = 'Standard Double';
    
    DateTime checkIn = _preselectedHotelCheckIn ?? _itinerary.startDate ?? DateTime.now();
    DateTime checkOut = _preselectedHotelCheckOut ?? _itinerary.endDate ?? checkIn.add(const Duration(days: 3));

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setStateBuilder) {
            return AlertDialog(
              title: const Text('Book Hotel Details'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(hotel.name),
                      subtitle: Text(hotel.formattedAddress),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: nameController,
                      decoration: const InputDecoration(
                        labelText: 'Lead Guest Full Name',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: emailController,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                        labelText: 'Guest Email',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () async {
                              final picked = await showDatePicker(
                                context: context,
                                initialDate: checkIn,
                                firstDate: DateTime.now().subtract(const Duration(days: 30)),
                                lastDate: DateTime.now().add(const Duration(days: 365)),
                              );
                              if (picked != null) {
                                setStateBuilder(() {
                                  checkIn = picked;
                                  if (checkOut.isBefore(checkIn)) {
                                    checkOut = checkIn.add(const Duration(days: 1));
                                  }
                                });
                              }
                            },
                            child: Text('Check-in: ${_formatDate(checkIn)}'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () async {
                              final picked = await showDatePicker(
                                context: context,
                                initialDate: checkOut,
                                firstDate: checkIn.add(const Duration(days: 1)),
                                lastDate: DateTime.now().add(const Duration(days: 365)),
                              );
                              if (picked != null) {
                                setStateBuilder(() {
                                  checkOut = picked;
                                });
                              }
                            },
                            child: Text('Check-out: ${_formatDate(checkOut)}'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: roomType,
                      decoration: const InputDecoration(
                        labelText: 'Room Selection',
                        border: OutlineInputBorder(),
                      ),
                      items: ['Single Room', 'Standard Double', 'Deluxe King', 'Executive Suite']
                          .map((val) => DropdownMenuItem(value: val, child: Text(val)))
                          .toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setStateBuilder(() {
                            roomType = val;
                          });
                        }
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0E7C86),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () {
                    final name = nameController.text.trim();
                    final email = emailController.text.trim();
                    if (name.isEmpty || email.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Please fill out all booking details.')),
                      );
                      return;
                    }

                    final nights = checkOut.difference(checkIn).inDays;
                    final pricePerNight = roomType.contains('Suite') ? 280.0 : (roomType.contains('Deluxe') ? 180.0 : 120.0);
                    final totalCost = nights * pricePerNight;

                    // Save hotel booking
                    final booking = HotelBooking(
                      hotel: hotel,
                      checkInDate: checkIn,
                      checkOutDate: checkOut,
                      guestName: name,
                      guestEmail: email,
                      guestCount: guestCount,
                      roomType: roomType,
                      price: totalCost,
                    );

                    setState(() {
                      _itinerary = _itinerary.addHotelBooking(booking);
                      _preselectedHotelCheckIn = null;
                      _preselectedHotelCheckOut = null;
                    });

                    Navigator.of(context).pop();
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Hotel "${hotel.name}" booked successfully!')),
                    );
                    setState(() {
                      _currentTab = 0; // Switch to dashboard
                    });
                  },
                  child: const Text('Book Stay'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // ==================== TRANSPORT TAB ====================
  Widget _buildTransportTab() {
    // Generate some mock options representing the current destination
    final location = _itinerary.destination ?? 'Tokyo';
    final transports = [
      _MockTransportOption('Bullet Train (Shinkansen)', 'JR East', 'Tokyo Terminal', 'Kyoto Station', 130.0, '2 hrs 15 mins', Icons.train_rounded),
      _MockTransportOption('Express Airport Bus', 'Limousine Bus Co.', 'Haneda Airport', 'Shinjuku Hotel Area', 25.0, '45 mins', Icons.directions_bus_rounded),
      _MockTransportOption('Tesla Model 3 Rental', 'Nippon Rent-A-Car', 'Downtown Agency', 'Downtown Agency', 85.0, 'Per day', Icons.directions_car_rounded),
      _MockTransportOption('Tokyo Metro Pass', 'Tokyo Subway Corp', 'All Tokyo lines', 'All Tokyo lines', 12.0, '24 Hour Pass', Icons.subway_rounded),
    ];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Available Transit & Transport Options',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        Text(
          'Connecting routes and passes matching: $location',
          style: TextStyle(color: Colors.grey[600], fontSize: 12),
        ),
        const SizedBox(height: 16),
        ...transports.map((t) => _buildTransportOptionCard(t)),
      ],
    );
  }

  Widget _buildTransportOptionCard(_MockTransportOption option) {
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: const Color(0xFFD35400).withOpacity(0.1),
              foregroundColor: const Color(0xFFD35400),
              radius: 24,
              child: Icon(option.icon, size: 28),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    option.name,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                  Text(
                    'Operator: ${option.operatorName}',
                    style: TextStyle(color: Colors.grey[600], fontSize: 11),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Route: ${option.from} ➔ ${option.to}',
                    style: TextStyle(fontSize: 12, color: Colors.grey[850]),
                  ),
                  Text(
                    'Duration: ${option.duration}',
                    style: TextStyle(fontSize: 11, color: Colors.grey[600], fontStyle: FontStyle.italic),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '\$${option.price.toStringAsFixed(2)}',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFFD35400)),
                ),
                const SizedBox(height: 10),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFD35400),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: () => _showBookTransportDialog(option),
                  child: const Text('Book', style: TextStyle(fontSize: 12)),
                ),
              ],
            )
          ],
        ),
      ),
    );
  }

  void _showBookTransportDialog(_MockTransportOption option) {
    final nameController = TextEditingController();
    final emailController = TextEditingController();
    DateTime departureTime = DateTime.now();

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setStateBuilder) {
            return AlertDialog(
              title: const Text('Book Transport Details'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(option.name),
                      subtitle: Text('${option.from} to ${option.to}'),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: nameController,
                      decoration: const InputDecoration(
                        labelText: 'Passenger Full Name',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: emailController,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                        labelText: 'Passenger Email',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () async {
                              final datePicked = await showDatePicker(
                                context: context,
                                initialDate: departureTime,
                                firstDate: DateTime.now().subtract(const Duration(days: 30)),
                                lastDate: DateTime.now().add(const Duration(days: 365)),
                              );
                              if (datePicked != null) {
                                final timePicked = await showTimePicker(
                                  context: context,
                                  initialTime: TimeOfDay.fromDateTime(departureTime),
                                );
                                if (timePicked != null) {
                                  setStateBuilder(() {
                                    departureTime = DateTime(
                                      datePicked.year,
                                      datePicked.month,
                                      datePicked.day,
                                      timePicked.hour,
                                      timePicked.minute,
                                    );
                                  });
                                }
                              }
                            },
                            child: Text('Date: ${_formatDate(departureTime)} ${_formatTime(departureTime)}'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFD35400),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () {
                    final name = nameController.text.trim();
                    final email = emailController.text.trim();
                    if (name.isEmpty || email.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Please fill out all booking details.')),
                      );
                      return;
                    }

                    // Save booking
                    final booking = TransportBooking(
                      type: option.name.contains('Train') ? 'Train' : (option.name.contains('Bus') ? 'Bus' : 'Rental'),
                      operatorName: option.operatorName,
                      departureLocation: option.from,
                      arrivalLocation: option.to,
                      departureTime: departureTime,
                      arrivalTime: departureTime.add(const Duration(hours: 2)), // Mock arrival
                      passengerName: name,
                      passengerEmail: email,
                      price: option.price,
                    );

                    setState(() {
                      _itinerary = _itinerary.addTransportBooking(booking);
                    });

                    Navigator.of(context).pop();
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('${option.name} booking complete!')),
                    );
                    setState(() {
                      _currentTab = 0; // Switch to dashboard
                    });
                  },
                  child: const Text('Confirm Booking'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // ==================== MANUAL ACTIONS & DIALOGS ====================
  void _showEditDestinationDialog() {
    final controller = TextEditingController(text: _itinerary.destination);
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Set Destination'),
          content: TextField(
            controller: controller,
            decoration: const InputDecoration(
              labelText: 'Destination Name',
              hintText: 'e.g. Kyoto, Japan',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                final txt = controller.text.trim();
                setState(() {
                  _itinerary = _itinerary.copyWith(destination: txt);
                });
                Navigator.of(context).pop();
              },
              child: const Text('Save'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _selectManualDateRange() async {
    final initialRange = (_itinerary.startDate != null && _itinerary.endDate != null)
        ? DateTimeRange(start: _itinerary.startDate!, end: _itinerary.endDate!)
        : null;

    final pickedRange = await showDateRangePicker(
      context: context,
      initialDateRange: initialRange,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 365 * 2)),
      builder: (context, child) {
        return Theme(
          data: ThemeData.light().copyWith(
            colorScheme: const ColorScheme.light(
              primary: Color(0xFF0E7C86),
              onPrimary: Colors.white,
              surface: Colors.white,
              onSurface: Colors.black,
            ),
          ),
          child: child!,
        );
      },
    );

    if (pickedRange != null) {
      setState(() {
        _itinerary = _itinerary.setManualDates(pickedRange.start, pickedRange.end);
        _checkReminders();
      });
    }
  }

  void _showAddActivityDialog() {
    final nameController = TextEditingController();
    final locationController = TextEditingController();
    final notesController = TextEditingController();
    
    DateTime selectedDate = _itinerary.startDate ?? DateTime(2026, 6, 25);
    TimeOfDay selectedTime = const TimeOfDay(hour: 12, minute: 0);
    int durationMinutes = 60;

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setStateBuilder) {
            return AlertDialog(
              title: const Text('Add Activity'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: nameController,
                      decoration: const InputDecoration(
                        labelText: 'Activity Name',
                        hintText: 'e.g. Visit Golden Pavilion',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: locationController,
                      decoration: const InputDecoration(
                        labelText: 'Location Address',
                        hintText: 'e.g. Kyoto, Japan',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () async {
                              final picked = await showDatePicker(
                                context: context,
                                initialDate: selectedDate,
                                firstDate: DateTime.now().subtract(const Duration(days: 30)),
                                lastDate: DateTime.now().add(const Duration(days: 365)),
                              );
                              if (picked != null) {
                                setStateBuilder(() {
                                  selectedDate = picked;
                                });
                              }
                            },
                            child: Text('Date: ${_formatDate(selectedDate)}'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () async {
                              final picked = await showTimePicker(
                                context: context,
                                initialTime: selectedTime,
                              );
                              if (picked != null) {
                                setStateBuilder(() {
                                  selectedTime = picked;
                                });
                              }
                            },
                            child: Text('Time: ${selectedTime.format(context)}'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<int>(
                      value: durationMinutes,
                      decoration: const InputDecoration(
                        labelText: 'Duration',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(value: 30, child: Text('30 Minutes')),
                        DropdownMenuItem(value: 60, child: Text('1 Hour')),
                        DropdownMenuItem(value: 90, child: Text('1.5 Hours')),
                        DropdownMenuItem(value: 120, child: Text('2 Hours')),
                        DropdownMenuItem(value: 180, child: Text('3 Hours')),
                        DropdownMenuItem(value: 240, child: Text('4 Hours')),
                      ],
                      onChanged: (val) {
                        if (val != null) {
                          setStateBuilder(() {
                            durationMinutes = val;
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: notesController,
                      decoration: const InputDecoration(
                        labelText: 'Special Notes (Optional)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0E7C86),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () {
                    final name = nameController.text.trim();
                    final loc = locationController.text.trim();
                    if (name.isEmpty || loc.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Please enter name and location.')),
                      );
                      return;
                    }

                    final startTime = DateTime(
                      selectedDate.year,
                      selectedDate.month,
                      selectedDate.day,
                      selectedTime.hour,
                      selectedTime.minute,
                    );

                    final activity = ActivityItem(
                      id: DateTime.now().millisecondsSinceEpoch.toString(),
                      name: name,
                      startTime: startTime,
                      durationMinutes: durationMinutes,
                      location: loc,
                      notes: notesController.text.trim().isEmpty ? null : notesController.text.trim(),
                    );

                    setState(() {
                      _itinerary = _itinerary.addActivity(activity);
                      _checkReminders();
                    });

                    Navigator.of(context).pop();
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('"${name}" added to itinerary!')),
                    );
                  },
                  child: const Text('Add'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showTimeSimulatorDialog() {
    int hour = _mockTime.hour;
    int minute = _mockTime.minute;

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setStateBuilder) {
            return AlertDialog(
              title: const Text('Time Alert Simulator'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Manually shift the current time to trigger the alerts/warnings instantly for testing.',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  const SizedBox(height: 16),
                  CheckboxListTile(
                    title: const Text('Enable Time Simulation'),
                    value: _useMockTime,
                    onChanged: (val) {
                      setStateBuilder(() {
                        _useMockTime = val ?? false;
                      });
                    },
                  ),
                  if (_useMockTime) ...[
                    const Divider(),
                    const Text('Set Simulated Time (June 25, 2026):', style: TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        DropdownButton<int>(
                          value: hour,
                          items: List.generate(24, (i) => DropdownMenuItem(value: i, child: Text(i.toString().padLeft(2, '0')))),
                          onChanged: (val) {
                            if (val != null) {
                              setStateBuilder(() {
                                hour = val;
                                _mockTime = DateTime(2026, 6, 25, hour, minute);
                              });
                            }
                          },
                        ),
                        const Text(' : ', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                        DropdownButton<int>(
                          value: minute,
                          items: List.generate(60, (i) => DropdownMenuItem(value: i, child: Text(i.toString().padLeft(2, '0')))),
                          onChanged: (val) {
                            if (val != null) {
                              setStateBuilder(() {
                                minute = val;
                                _mockTime = DateTime(2026, 6, 25, hour, minute);
                              });
                            }
                          },
                        ),
                      ],
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                  },
                  child: const Text('Close'),
                ),
                ElevatedButton(
                  onPressed: () {
                    setState(() {
                      // Apply simulator setting
                      _checkReminders();
                    });
                    Navigator.of(context).pop();
                  },
                  child: const Text('Apply Simulation'),
                )
              ],
            );
          },
        );
      },
    );
  }

  // HTML Export Generator
  String _generateHtmlItinerary() {
    final destination = _itinerary.destination ?? 'My Destination';
    final datesStr = (_itinerary.startDate != null && _itinerary.endDate != null)
        ? '${_formatDate(_itinerary.startDate!)} - ${_formatDate(_itinerary.endDate!)}'
        : 'Dates not specified';

    final flightsHtml = _itinerary.bookedFlights.isEmpty
        ? '<div class="no-items">No flights booked.</div>'
        : _itinerary.bookedFlights.map((f) => '''
          <div class="card">
            <div class="card-header">
              <span class="card-title">${f.airline} (${f.flightNumber})</span>
              <span class="badge badge-flight">FLIGHT</span>
            </div>
            <div class="route-line">
              <div>
                <strong>${f.departureIata}</strong><br>
                <small>${f.departureAirport}</small><br>
                <span class="time-text">${_formatDate(f.departureTime)} at ${_formatTime(f.departureTime)}</span>
              </div>
              <div style="font-size: 20px;">➔</div>
              <div style="text-align: right;">
                <strong>${f.arrivalIata}</strong><br>
                <small>${f.arrivalAirport}</small><br>
                <span class="time-text">${_formatDate(f.arrivalTime)} at ${_formatTime(f.arrivalTime)}</span>
              </div>
            </div>
            <div class="card-footer">
              <span>Passenger: <strong>${f.passengerName}</strong> (${f.seatClass})</span>
              <span class="price">\$${f.price.toStringAsFixed(0)}</span>
            </div>
          </div>
        ''').join('\n');

    final hotelsHtml = _itinerary.bookedHotels.isEmpty
        ? '<div class="no-items">No lodging booked.</div>'
        : _itinerary.bookedHotels.map((h) => '''
          <div class="card">
            <div class="card-header">
              <span class="card-title">${h.hotel.name}</span>
              <span class="badge badge-hotel">LODGING</span>
            </div>
            <p><strong>Address:</strong> ${h.hotel.formattedAddress}</p>
            <p><strong>Check-in:</strong> ${_formatDate(h.checkInDate)} &nbsp;|&nbsp; <strong>Check-out:</strong> ${_formatDate(h.checkOutDate)}</p>
            <div class="card-footer">
              <span>Guest: <strong>${h.guestName}</strong> (${h.roomType})</span>
              <span class="price">\$${h.price.toStringAsFixed(0)}</span>
            </div>
          </div>
        ''').join('\n');

    final transportHtml = _itinerary.bookedTransports.isEmpty
        ? '<div class="no-items">No transport booked.</div>'
        : _itinerary.bookedTransports.map((t) => '''
          <div class="card">
            <div class="card-header">
              <span class="card-title">${t.type} - ${t.operatorName}</span>
              <span class="badge badge-transit">TRANSIT</span>
            </div>
            <p><strong>Route:</strong> ${t.departureLocation} ➔ ${t.arrivalLocation}</p>
            <p><strong>Departure:</strong> ${_formatDate(t.departureTime)} at ${_formatTime(t.departureTime)}</p>
            <div class="card-footer">
              <span>Passenger: <strong>${t.passengerName}</strong></span>
              <span class="price">\$${t.price.toStringAsFixed(0)}</span>
            </div>
          </div>
        ''').join('\n');

    // Group activities by date
    final Map<DateTime, List<ActivityItem>> grouped = {};
    for (final act in _itinerary.activities) {
      final date = DateTime(act.startTime.year, act.startTime.month, act.startTime.day);
      grouped.putIfAbsent(date, () => []).add(act);
    }
    final sortedDates = grouped.keys.toList()..sort();

    var activitiesHtml = '';
    if (sortedDates.isEmpty) {
      activitiesHtml = '<div class="no-items">No activities scheduled.</div>';
    } else {
      for (final date in sortedDates) {
        final acts = grouped[date]!;
        activitiesHtml += '''
          <div class="day-section">
            <div class="day-header">${_formatFullDate(date)}</div>
            <div class="timeline">
        ''';
        for (final act in acts) {
          activitiesHtml += '''
            <div class="timeline-item">
              <div class="timeline-time">
                <strong>${_formatTime(act.startTime)}</strong><br>
                <small>${act.durationMinutes} mins</small>
              </div>
              <div class="timeline-content">
                <div class="timeline-title">${act.name}</div>
                <div style="color: #666; font-size: 13px; margin-top: 4px;">
                  📍 ${act.location}
                </div>
                ${act.notes != null && act.notes!.isNotEmpty ? '<div class="timeline-notes">${act.notes}</div>' : ''}
              </div>
            </div>
          ''';
        }
        activitiesHtml += '</div></div>';
      }
    }

    return """
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Travel Itinerary - $destination</title>
  <link href="https://fonts.googleapis.com/css2?family=Inter:wght@400;500;600;700&display=swap" rel="stylesheet">
  <style>
    body {
      font-family: 'Inter', -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
      line-height: 1.6;
      color: #333;
      background-color: #f4f7f8;
      margin: 0;
      padding: 0;
    }
    .container {
      max-width: 800px;
      margin: 40px auto;
      padding: 0 20px;
    }
    .header {
      background: linear-gradient(135deg, #0E7C86 0%, #095A62 100%);
      color: white;
      padding: 40px;
      border-radius: 20px;
      box-shadow: 0 10px 25px rgba(14, 124, 134, 0.15);
      margin-bottom: 30px;
    }
    .header h1 {
      margin: 0 0 10px 0;
      font-size: 32px;
      font-weight: 700;
    }
    .header p {
      margin: 0;
      font-size: 16px;
      color: rgba(255, 255, 255, 0.85);
      font-weight: 500;
    }
    .section-title {
      font-size: 20px;
      font-weight: 700;
      color: #0E7C86;
      margin: 40px 0 20px 0;
      border-bottom: 2px solid #e0e6e8;
      padding-bottom: 8px;
    }
    .card {
      background: white;
      border-radius: 16px;
      padding: 20px;
      margin-bottom: 16px;
      box-shadow: 0 4px 12px rgba(0,0,0,0.03);
      border: 1px solid #edf1f2;
    }
    .card-header {
      display: flex;
      justify-content: space-between;
      align-items: center;
      margin-bottom: 12px;
    }
    .card-title {
      font-weight: 700;
      font-size: 16px;
      color: #1a1a1a;
    }
    .badge {
      font-size: 10px;
      font-weight: 700;
      padding: 4px 8px;
      border-radius: 6px;
      letter-spacing: 0.5px;
    }
    .badge-flight { background-color: #e8f0fe; color: #1a73e8; }
    .badge-hotel { background-color: #e6f4ea; color: #137333; }
    .badge-transit { background-color: #fef7e0; color: #b06000; }
    .route-line {
      display: flex;
      justify-content: space-between;
      align-items: center;
      background: #f8fafb;
      padding: 16px;
      border-radius: 10px;
      margin: 12px 0;
    }
    .time-text {
      font-size: 12px;
      color: #666;
      font-weight: 500;
    }
    .card-footer {
      display: flex;
      justify-content: space-between;
      align-items: center;
      margin-top: 12px;
      font-size: 13px;
      border-top: 1px dashed #edf1f2;
      padding-top: 12px;
    }
    .price {
      font-weight: 700;
      color: #0E7C86;
      font-size: 16px;
    }
    .no-items {
      color: #888;
      font-style: italic;
      padding: 16px;
      background: white;
      border-radius: 12px;
      border: 1px dashed #ccc;
      text-align: center;
    }
    /* Day Schedule */
    .day-section {
      background: white;
      border-radius: 16px;
      padding: 24px;
      margin-bottom: 24px;
      box-shadow: 0 4px 12px rgba(0,0,0,0.03);
      border: 1px solid #edf1f2;
    }
    .day-header {
      font-size: 16px;
      font-weight: 700;
      color: #0E7C86;
      background: #f0f7f8;
      padding: 10px 16px;
      border-radius: 8px;
      margin-bottom: 20px;
    }
    .timeline {
      position: relative;
      padding-left: 20px;
      border-left: 2px solid #e0e6e8;
      margin-left: 10px;
    }
    .timeline-item {
      display: flex;
      margin-bottom: 24px;
      position: relative;
    }
    .timeline-item::before {
      content: '';
      position: absolute;
      left: -27px;
      top: 6px;
      width: 12px;
      height: 12px;
      border-radius: 50%;
      background-color: #0E7C86;
      border: 2px solid white;
    }
    .timeline-time {
      min-width: 80px;
      font-size: 13px;
      color: #0E7C86;
      line-height: 1.3;
    }
    .timeline-content {
      flex: 1;
      padding-left: 15px;
    }
    .timeline-title {
      font-weight: 600;
      font-size: 15px;
      color: #1a1a1a;
    }
    .timeline-notes {
      margin-top: 8px;
      padding: 8px 12px;
      background: #f8fafb;
      border-radius: 6px;
      font-size: 12px;
      color: #555;
      font-style: italic;
      border-left: 3px solid #0E7C86;
    }
    @media (max-width: 600px) {
      .timeline-item {
        flex-direction: column;
      }
      .timeline-time {
        margin-bottom: 6px;
      }
      .timeline-content {
        padding-left: 0;
      }
    }
  </style>
</head>
<body>
  <div class="container">
    <div class="header">
      <h1>Trip to $destination</h1>
      <p>$datesStr</p>
    </div>

    <div class="section-title">Flights</div>
    $flightsHtml

    <div class="section-title">Hotels & Stays</div>
    $hotelsHtml

    <div class="section-title">Other Transport</div>
    $transportHtml

    <div class="section-title">Daily Itinerary & Schedule</div>
    $activitiesHtml
  </div>
</body>
</html>
""";
  }

  // Share Itinerary Dialog
  void _showShareItineraryDialog() {
    final htmlContent = _generateHtmlItinerary();
    
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.share_rounded, color: Color(0xFF0E7C86)),
              SizedBox(width: 10),
              Text('Share Itinerary'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Export your itinerary to a premium, styled HTML file. Others can open this file in any web browser on their mobile, laptop, or tablet without needing this app!',
                style: TextStyle(fontSize: 13, color: Colors.black87),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0E7C86),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.all(12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                icon: const Icon(Icons.copy_rounded),
                label: const Text('Copy HTML Code to Clipboard'),
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: htmlContent));
                  if (!context.mounted) return;
                  Navigator.of(context).pop();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('HTML code copied to clipboard successfully!')),
                  );
                },
              ),
              const SizedBox(height: 10),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF16A085),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.all(12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                icon: const Icon(Icons.save_alt_rounded),
                label: const Text('Save to Downloads (itinerary.html)'),
                onPressed: () {
                  try {
                    final file = File('C:/Users/amruth.ks/Downloads/itinerary.html');
                    file.writeAsStringSync(htmlContent);
                    Navigator.of(context).pop();
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Saved successfully to Downloads/itinerary.html!'),
                        backgroundColor: Colors.green,
                      ),
                    );
                  } catch (e) {
                    Navigator.of(context).pop();
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Failed to save file: $e')),
                    );
                  }
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }
}

class _MockTransportOption {
  _MockTransportOption(this.name, this.operatorName, this.from, this.to, this.price, this.duration, this.icon);
  final String name;
  final String operatorName;
  final String from;
  final String to;
  final double price;
  final String duration;
  final IconData icon;
}
