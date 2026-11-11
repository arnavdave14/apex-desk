import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart'
    show StateNotifier, StateNotifierProvider;
import '../services/inquiry_service.dart';
import '../models/inquiry_model.dart';

// ─── State ────────────────────────────────────────────────────
class LeadsState {
  final List<InquiryModel> leads;
  final bool isLoading;
  final String? error;

  const LeadsState({
    this.leads = const [],
    this.isLoading = false,
    this.error,
  });

  LeadsState copyWith({
    List<InquiryModel>? leads,
    bool? isLoading,
    String? error,
  }) =>
      LeadsState(
        leads: leads ?? this.leads,
        isLoading: isLoading ?? this.isLoading,
        error: error,
      );
}

// ─── Providers ───────────────────────────────────────────────
final inquiryServiceProvider =
    Provider<InquiryService>((ref) => InquiryService());

final leadsProvider = StateNotifierProvider<LeadsNotifier, LeadsState>((ref) {
  final service = ref.read(inquiryServiceProvider);
  return LeadsNotifier(service)..load();
});

// ─── Notifier ─────────────────────────────────────────────────
class LeadsNotifier extends StateNotifier<LeadsState> {
  final InquiryService _service;

  LeadsNotifier(this._service) : super(const LeadsState());

  Future<void> load() async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final leads = await _service.fetchInquiries();
      state = state.copyWith(leads: leads, isLoading: false);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<void> refresh() => load();

  // ── Create ──────────────────────────────────────────────────
  Future<InquiryModel> addLead(InquiryModel lead,
      {List<String>? extraPhones}) async {
    final created =
        await _service.createInquiry(lead, extraPhones: extraPhones);
    if (created != null) {
      state = state.copyWith(leads: [created, ...state.leads]);
      return created;
    }
    throw Exception('Failed to create lead');
  }

  // ── Update ──────────────────────────────────────────────────
  Future<InquiryModel> updateLead(String id, Map<String, dynamic> data) async {
    final updated = await _service.updateInquiry(id, data);
    if (updated != null) {
      state = state.copyWith(
        leads: state.leads.map((l) => l.id == id ? updated : l).toList(),
      );
      return updated;
    }
    throw Exception('Failed to update lead');
  }

  // ── Confirm ─────────────────────────────────────────────────
  Future<InquiryModel> confirmLead(String id) async {
    final updated = await _service.confirmInquiry(id);
    if (updated != null) {
      state = state.copyWith(
        leads: state.leads.map((l) => l.id == id ? updated : l).toList(),
      );
      return updated;
    }
    throw Exception('Failed to confirm lead');
  }

  // ── Status change ────────────────────────────────────────────
  Future<InquiryModel> updateStatus(String id, String newStatus) async {
    final updated = await _service.updateInquiryStatus(id, newStatus);
    if (updated != null) {
      state = state.copyWith(
        leads: state.leads.map((l) => l.id == id ? updated : l).toList(),
      );
      return updated;
    }
    throw Exception('Failed to update status');
  }

  // ── Visibility toggle ─────────────────────────────────────────
  Future<void> toggleVisibility(String id, bool isVisible) async {
    final success = await _service.toggleVisibility(id, isVisible);
    if (success) {
      state = state.copyWith(
        leads: state.leads.map((l) {
          if (l.id == id) {
            return l.copyWith(isVisibleToEmployee: isVisible);
          }
          return l;
        }).toList(),
      );
    }
  }

  // ── Request Project Conversion (Employee) ───────────────────
  Future<InquiryModel> requestConversion(
    String id, {
    String? notes,
    double? quotedBudget,
  }) async {
    final updated = await _service.requestConversion(
      id,
      notes: notes,
      quotedBudget: quotedBudget,
    );
    if (updated != null) {
      state = state.copyWith(
        leads: state.leads.map((l) => l.id == id ? updated : l).toList(),
      );
      return updated;
    }
    throw Exception('Failed to request project conversion');
  }

  // ── Reject Project Conversion (Admin) ───────────────────────
  Future<InquiryModel> rejectConversion(
    String id, {
    required String reason,
  }) async {
    final updated = await _service.rejectConversion(id, reason: reason);
    if (updated != null) {
      state = state.copyWith(
        leads: state.leads.map((l) => l.id == id ? updated : l).toList(),
      );
      return updated;
    }
    throw Exception('Failed to reject project conversion');
  }

  // ── Delete ──────────────────────────────────────────────────
  Future<void> deleteLead(String id) async {
    await _service.deleteInquiry(id);
    state =
        state.copyWith(leads: state.leads.where((l) => l.id != id).toList());
  }

  // ── Batch Delete (persisted in PostgreSQL backend) ──────────
  Future<void> deleteMultiple(Set<String> ids) async {
    final deletedIds = <String>{};
    for (final id in ids) {
      await _service.deleteInquiry(id);
      deletedIds.add(id);
    }
    state = state.copyWith(
      leads: state.leads.where((l) => !deletedIds.contains(l.id)).toList(),
    );
  }

  void deleteMultipleLocal(Set<String> ids) {
    deleteMultiple(ids);
  }

  // ── Frontend-only Reorder ───────────────────────────────────
  void reorderLocal(int oldIndex, int newIndex) {
    final List<InquiryModel> current = List.from(state.leads);
    if (oldIndex >= 0 &&
        oldIndex < current.length &&
        newIndex >= 0 &&
        newIndex < current.length) {
      final item = current.removeAt(oldIndex);
      current.insert(newIndex, item);
      state = state.copyWith(leads: current);
    }
  }

  // ── Follow-up (updates local lead copy) ─────────────────────
  Future<LeadFollowup> addFollowUp(
    String leadId,
    String note, {
    DateTime? followupDate,
    String followupType = 'Call',
    bool isCompleted = false,
  }) async {
    final followup = await _service.addFollowUp(
      leadId,
      note,
      followupDate: followupDate,
      followupType: followupType,
      isCompleted: isCompleted,
    );
    if (followup != null) {
      state = state.copyWith(
        leads: state.leads.map((l) {
          if (l.id == leadId) {
            return l.copyWith(
              nextFollowup: followupDate ?? l.nextFollowup,
              followUps: [followup, ...l.followUps],
            );
          }
          return l;
        }).toList(),
      );
      return followup;
    }
    throw Exception('Failed to add follow-up');
  }

  Future<LeadFollowup> updateFollowUp(
    String leadId,
    int followupId,
    String note, {
    DateTime? followupDate,
    String followupType = 'Call',
  }) async {
    final updated = await _service.updateFollowUp(
      leadId,
      followupId,
      note,
      followupDate: followupDate,
      followupType: followupType,
    );
    if (updated != null) {
      state = state.copyWith(
        leads: state.leads.map((l) {
          if (l.id == leadId) {
            return l.copyWith(
              nextFollowup: followupDate ?? l.nextFollowup,
              followUps: l.followUps
                  .map((f) => f.id == followupId ? updated : f)
                  .toList(),
            );
          }
          return l;
        }).toList(),
      );
      return updated;
    }
    throw Exception('Failed to update follow-up');
  }

  Future<void> deleteFollowUp(String leadId, int followupId) async {
    await _service.deleteFollowUp(leadId, followupId);
    state = state.copyWith(
      leads: state.leads.map((l) {
        if (l.id == leadId) {
          return l.copyWith(
            followUps: l.followUps.where((f) => f.id != followupId).toList(),
          );
        }
        return l;
      }).toList(),
    );
  }

  // ── Convert Lead to Project ──────────────────────────────────
  Future<Map<String, dynamic>> convertLeadToProject(String leadId) async {
    final result = await _service.convertLeadToProject(leadId);
    if (result != null) {
      await load();
      return result;
    }
    throw Exception('Failed to convert lead to project');
  }

  // ── Load follow-ups for a specific lead ─────────────────────
  Future<void> loadFollowUps(String leadId) async {
    final followups = await _service.getFollowUps(leadId);
    state = state.copyWith(
      leads: state.leads.map((l) {
        if (l.id == leadId) return l.copyWith(followUps: followups);
        return l;
      }).toList(),
    );
  }

  // ── Load payments for a specific lead ───────────────────────
  Future<void> loadPayments(String leadId) async {
    final payments = await _service.getPayments(leadId);
    state = state.copyWith(
      leads: state.leads.map((l) {
        if (l.id == leadId) return l.copyWith(payments: payments);
        return l;
      }).toList(),
    );
  }

  // ── Load contacts for a specific lead ───────────────────────
  Future<void> loadContacts(String leadId) async {
    final contacts = await _service.getContacts(leadId);
    state = state.copyWith(
      leads: state.leads.map((l) {
        if (l.id == leadId) return l.copyWith(contacts: contacts);
        return l;
      }).toList(),
    );
  }

  Future<LeadContact> addContact(
    String leadId,
    String phoneNumber, {
    String? contactName,
    String contactType = 'Phone',
    bool isPrimary = false,
  }) async {
    final contact = await _service.addContact(
      leadId,
      phoneNumber,
      contactName: contactName,
      contactType: contactType,
      isPrimary: isPrimary,
    );
    if (contact != null) {
      await loadContacts(leadId);
      return contact;
    }
    throw Exception('Failed to add contact');
  }

  Future<void> deleteContact(String leadId, int contactId) async {
    await _service.deleteContact(leadId, contactId);
    await loadContacts(leadId);
  }

  // ── Link project to lead ─────────────────────────────────────
  Future<InquiryModel> linkProject(String leadId, String projectId) async {
    final updated = await _service.updateInquiry(leadId, {
      'status': 'Confirmed',
      'project_id': int.tryParse(projectId),
    });
    if (updated != null) {
      state = state.copyWith(
        leads: state.leads.map((l) => l.id == leadId ? updated : l).toList(),
      );
      return updated;
    }
    throw Exception('Failed to link project');
  }

  // ── WhatsApp message ─────────────────────────────────────────
  Future<LeadWhatsAppMessage?> saveWhatsAppMessage(
    String leadId,
    String template, {
    String? attachmentUrl,
    String? attachmentName,
  }) async {
    final msg = await _service.saveWhatsAppMessage(
      leadId,
      template,
      attachmentUrl: attachmentUrl,
      attachmentName: attachmentName,
    );
    if (msg != null) {
      state = state.copyWith(
        leads: state.leads.map((l) {
          if (l.id == leadId) return l.copyWith(whatsAppMessage: msg);
          return l;
        }).toList(),
      );
    }
    return msg;
  }
}

// ─── Backward compat alias ────────────────────────────────────
// Keep adminInquiriesProvider pointing to the same stream as a StreamProvider
// for screens that haven't been updated yet
final adminInquiriesProvider = StreamProvider<List<InquiryModel>>((ref) {
  // emit whenever leadsProvider changes
  return Stream.fromFuture(
    Future.value(ref.watch(leadsProvider).leads),
  ).asyncExpand((_) async* {
    yield ref.watch(leadsProvider).leads;
  });
});

/// Alias pointing to leadsProvider for inquiry/lead access
final inquiriesProvider = leadsProvider;
