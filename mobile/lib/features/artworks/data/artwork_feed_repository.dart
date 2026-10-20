import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Live feed of published artworks via Supabase Realtime. Reads go straight to
/// Supabase (protected by RLS); writes that need business rules go through
/// the FastAPI backend.
final artworkFeedProvider =
    StreamProvider.autoDispose<List<Map<String, dynamic>>>(
      (ref) => Supabase.instance.client
          .from('artworks')
          .stream(primaryKey: ['id'])
          .eq('is_published', true)
          .order('created_at')
          .limit(50),
    );
