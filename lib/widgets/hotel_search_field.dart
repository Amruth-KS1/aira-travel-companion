import 'dart:async';

import 'package:flutter/material.dart';

import '../models/hotel_place.dart';
import '../services/geoapify_service.dart';

class HotelSearchField extends StatefulWidget {
  const HotelSearchField({
    super.key,
    required this.onHotelSelected,
    this.initialHotel,
    GeoapifyService? geoapifyService,
  }) : _geoapifyService = geoapifyService;

  final HotelPlace? initialHotel;
  final ValueChanged<HotelPlace> onHotelSelected;
  final GeoapifyService? _geoapifyService;

  @override
  State<HotelSearchField> createState() => _HotelSearchFieldState();
}

class _HotelSearchFieldState extends State<HotelSearchField> {
  late final GeoapifyService _geoapifyService;
  late final TextEditingController _controller;
  final FocusNode _focusNode = FocusNode();

  Timer? _debounce;
  List<HotelPlace> _suggestions = const [];
  bool _isLoading = false;
  String? _errorMessage;
  bool _hasSearched = false;

  @override
  void initState() {
    super.initState();
    _geoapifyService = widget._geoapifyService ?? GeoapifyService();
    _controller = TextEditingController(text: widget.initialHotel?.name ?? '');
  }

  @override
  void didUpdateWidget(covariant HotelSearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialHotel?.name != widget.initialHotel?.name &&
        widget.initialHotel != null) {
      _controller.text = widget.initialHotel!.name;
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _focusNode.dispose();
    if (widget._geoapifyService == null) {
      _geoapifyService.dispose();
    }
    super.dispose();
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 450), () {
      _search(value);
    });
  }

  Future<void> _search(String query) async {
    final trimmedQuery = query.trim();
    if (trimmedQuery.length < 2) {
      if (!mounted) {
        return;
      }
      setState(() {
        _suggestions = const [];
        _isLoading = false;
        _errorMessage = null;
        _hasSearched = false;
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _hasSearched = true;
    });

    try {
      final results = await _geoapifyService.searchHotels(trimmedQuery);
      if (!mounted || _controller.text.trim() != trimmedQuery) {
        return;
      }
      setState(() {
        _suggestions = results;
        _isLoading = false;
      });
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _suggestions = const [];
        _isLoading = false;
        _errorMessage = error is GeoapifyException
            ? error.message
            : 'Unable to search hotels. Please try again.';
      });
    }
  }

  void _selectHotel(HotelPlace hotel) {
    _debounce?.cancel();
    _controller.text = hotel.name;
    _focusNode.unfocus();
    setState(() {
      _suggestions = const [];
      _errorMessage = null;
      _hasSearched = false;
    });
    widget.onHotelSelected(hotel);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _controller,
          focusNode: _focusNode,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            labelText: 'Hotel name',
            hintText: 'Search hotels',
            prefixIcon: const Icon(Icons.hotel_outlined),
            suffixIcon: _isLoading
                ? const Padding(
                    padding: EdgeInsets.all(14),
                    child: SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : _controller.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear',
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          _controller.clear();
                          _onQueryChanged('');
                          setState(() {});
                        },
                      ),
            border: const OutlineInputBorder(),
          ),
          onChanged: (value) {
            setState(() {});
            _onQueryChanged(value);
          },
        ),
        const SizedBox(height: 8),
        _HotelSearchResults(
          isLoading: _isLoading,
          hasSearched: _hasSearched,
          errorMessage: _errorMessage,
          suggestions: _suggestions,
          onSelected: _selectHotel,
        ),
      ],
    );
  }
}

class _HotelSearchResults extends StatelessWidget {
  const _HotelSearchResults({
    required this.isLoading,
    required this.hasSearched,
    required this.errorMessage,
    required this.suggestions,
    required this.onSelected,
  });

  final bool isLoading;
  final bool hasSearched;
  final String? errorMessage;
  final List<HotelPlace> suggestions;
  final ValueChanged<HotelPlace> onSelected;

  @override
  Widget build(BuildContext context) {
    if (errorMessage != null) {
      return _SearchStateMessage(
        icon: Icons.error_outline,
        message: errorMessage!,
      );
    }

    if (!isLoading && hasSearched && suggestions.isEmpty) {
      return const _SearchStateMessage(
        icon: Icons.search_off_outlined,
        message: 'No hotels found.',
      );
    }

    if (suggestions.isEmpty) {
      return const SizedBox.shrink();
    }

    return Material(
      elevation: 2,
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 280),
        child: ListView.separated(
          padding: EdgeInsets.zero,
          shrinkWrap: true,
          itemCount: suggestions.length,
          separatorBuilder: (_, __) => const Divider(height: 1),
          itemBuilder: (context, index) {
            final hotel = suggestions[index];
            return ListTile(
              leading: const Icon(Icons.place_outlined),
              title: Text(
                hotel.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                hotel.formattedAddress,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              onTap: () => onSelected(hotel),
            );
          },
        ),
      ),
    );
  }
}

class _SearchStateMessage extends StatelessWidget {
  const _SearchStateMessage({
    required this.icon,
    required this.message,
  });

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(icon, color: colorScheme.onSurfaceVariant),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: colorScheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}
