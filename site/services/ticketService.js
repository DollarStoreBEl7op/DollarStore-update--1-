/**
 * site/services/ticketService.js
 * Frontend service layer for interacting with support tickets and messages.
 */
import { supabase } from '../assets/supabase-BtIX_baO.js'; // or configured client

export async function fetchUserTickets(userId) {
  const { data, error } = await supabase
    .from('tickets')
    .select('*, ticket_categories(name)')
    .eq('customer_id', userId)
    .order('created_at', { ascending: false });
  return { data, error };
}

export async function createTicket({ customer_id, category_id, subject, priority }) {
  const { data, error } = await supabase
    .from('tickets')
    .insert([{ customer_id, category_id, subject, priority, status: 'open' }])
    .select()
    .single();
  return { data, error };
}

export async function fetchTicketMessages(ticketId) {
  const { data, error } = await supabase
    .from('ticket_messages')
    .select('*')
    .eq('ticket_id', ticketId)
    .order('created_at', { ascending: true });
  return { data, error };
}

export async function sendTicketMessage({ ticket_id, sender_id, message }) {
  const { data, error } = await supabase
    .from('ticket_messages')
    .insert([{ ticket_id, sender_id, message }])
    .select()
    .single();
  return { data, error };
}
