import 'package:flutter/foundation.dart';
import '../../../core/constants/enums.dart';
import '../../../models/room_model.dart';

enum AvailabilityFilter {
  all('All'),
  immediate('Immediate'),
  nextMonth('Next Month');

  const AvailabilityFilter(this.label);
  final String label;
}

class DiscoveryProvider extends ChangeNotifier {
  String _searchQuery = '';
  RoomCategory? _selectedCategory;
  double? _maxRent;
  AvailabilityFilter _availability = AvailabilityFilter.all;

  String get searchQuery => _searchQuery;
  RoomCategory? get selectedCategory => _selectedCategory;
  double? get maxRent => _maxRent;
  AvailabilityFilter get availability => _availability;

  void setSearchQuery(String query) {
    _searchQuery = query.trim().toLowerCase();
    notifyListeners();
  }

  void setCategory(RoomCategory? category) {
    _selectedCategory = category;
    notifyListeners();
  }

  void setMaxRent(double? rent) {
    _maxRent = rent;
    notifyListeners();
  }

  void setAvailability(AvailabilityFilter filter) {
    _availability = filter;
    notifyListeners();
  }

  List<Room> applyFilters(List<Room> rooms) {
    return rooms.where((room) {
      if (!room.isPublicListed || !room.status.isAvailableForDiscovery) {
        return false;
      }
      if (_selectedCategory != null && room.category != _selectedCategory) {
        return false;
      }
      if (_maxRent != null && room.monthlyRent > _maxRent!) {
        return false;
      }
      if (_availability == AvailabilityFilter.immediate &&
          room.status != RoomStatus.vacant) {
        return false;
      }
      if (_availability == AvailabilityFilter.nextMonth &&
          room.status != RoomStatus.noticeGiven) {
        return false;
      }
      if (_searchQuery.isNotEmpty) {
        final haystack =
            '${room.city} ${room.locality} ${room.propertyName} ${room.roomNumber}'
                .toLowerCase();
        if (!haystack.contains(_searchQuery)) return false;
      }
      return true;
    }).toList();
  }
}
