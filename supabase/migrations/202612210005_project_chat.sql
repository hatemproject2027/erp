begin;
alter table public.chat_messages add column sender_name text;
alter table public.chat_messages add column sender_role public.erp_role;
create function public.send_project_message(p_project uuid,p_text text) returns uuid
language plpgsql security definer set search_path='' as $$
declare r public.erp_role;message_id uuid;display text;
begin
 r:=public.erp_role_for(p_project);
 if auth.uid() is null or r is null then raise exception 'Permission denied';end if;
 if p_text is null or length(trim(p_text)) not between 1 and 10000 then raise exception 'Message must contain 1 to 10000 characters';end if;
 select display_name into display from public.users_profile where id=auth.uid();
 insert into public.chat_messages(project_id,sender,text,sender_name,sender_role)
 values(p_project,auth.uid(),trim(p_text),coalesce(nullif(trim(display),''),'مستخدم'),r) returning id into message_id;
 return message_id;
end $$;
revoke all on function public.send_project_message(uuid,text) from public,anon;
grant execute on function public.send_project_message(uuid,text) to authenticated;
create index if not exists chat_project_recent on public.chat_messages(project_id,created_at desc,id);
commit;
