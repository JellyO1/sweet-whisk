const Map<String, String> stringsPt = {
  // Common
  'app_name': 'Sweet Whisk',
  'app_tagline': 'por Laura',
  'common.yes': 'Sim',
  'common.no': 'Não',
  'common.cancel': 'Cancelar',
  'common.save': 'Guardar',
  'common.save_changes': 'Guardar alterações',
  'common.create': 'Criar',
  'common.edit': 'Editar',
  'common.done': 'Concluído',
  'common.remove': 'Remover',
  'common.back': 'Voltar',
  'common.close': 'Fechar',
  'common.clear': 'Limpar',
  'common.add': 'Adicionar',
  'common.retry': 'Tentar novamente',
  'common.today': 'Hoje',
  'common.this_month': 'Este mês',
  'common.all': 'Todos',
  'common.optional': 'Opcional',
  'common.notes': 'Notas',
  'common.date': 'Data',
  'common.unit': 'Unidade',
  'common.quantity': 'Quantidade',
  'common.total': 'Total',
  'common.value': 'Valor',
  'common.estimated': 'est.',
  'common.archived': 'Arquivado',
  'common.unknown_error': 'Algo correu mal. Tente novamente.',

  // Navigation
  'nav.orders': 'Encomendas',
  'nav.calendar': 'Calendário',
  'nav.inventory': 'Inventário',
  'nav.reports': 'Relatórios',
  'nav.settings': 'Definições',

  // Categories, statuses and filters
  'category.cookie': 'Cookies',
  'category.cake': 'Bolos',
  'category.batter': 'Massas',
  'category.other': 'Outros',
  'category.cookie.singular': 'Cookie',
  'category.cake.singular': 'Bolo',
  'category.batter.singular': 'Massa',
  'category.other.singular': 'Outro',

  'status.open': 'Aberta',
  'status.closed': 'Concluída',
  'status.cancelled': 'Cancelada',
  'order.state.none': 'Por iniciar',
  'order.state.partial': 'Parcial',
  'order.state.fulfilled': 'Entregue',
  'order.ready_to_close': 'Pronta a concluir',
  'order.overdue': 'Atrasada',

  'filter.all': 'Todas',
  'filter.active': 'Ativas',
  'filter.partial': 'Parciais',
  'filter.closed': 'Concluídas',
  'filter.cancelled': 'Canceladas',

  'count.items.one': '{count} artigo',
  'count.items.other': '{count} artigos',
  'count.orders.one': '{count} encomenda',
  'count.orders.other': '{count} encomendas',
  'count.deliveries.one': '{count} entrega',
  'count.deliveries.other': '{count} entregas',

  // Inventory list
  'inventory.empty_title': 'Ainda não há artigos em stock',
  'inventory.empty_body':
      'Crie os cookies, bolos e massas que faz e depois adicione stock e use-os nas encomendas.',
  'inventory.add_first': 'Adicionar o primeiro artigo',
  'inventory.add_item': 'Novo artigo',
  'inventory.edit_item': 'Editar artigo',
  'inventory.no_results': 'Ainda não há artigos nesta categoria.',
  'inventory.stat_on_hand': 'Em stock',
  'inventory.stat_reserved': 'Reservado',
  'inventory.stat_available': 'Disponível',
  'inventory.stock_value': 'Valor em stock',
  'inventory.avg_cost': 'Custo médio',
  'inventory.per_unit': 'por {unit}',
  'inventory.show_archived': 'Mostrar arquivados ({count})',
  'inventory.hide_archived': 'Ocultar arquivados',
  'inventory.stock_overview': '{items} · Valor em stock {value}',
  'inventory.needs_title': 'Necessidades das encomendas',
  'inventory.needs_count.one': '1 artigo com necessidades em aberto',
  'inventory.needs_count.other': '{count} artigos com necessidades em aberto',
  'inventory.needs_none':
      'Nada por cozinhar, adicionar ou entregar para encomendas abertas.',
  'inventory.needs_close': 'Fechar necessidades das encomendas',
  'inventory.needs_show': 'Mostrar necessidades das encomendas',
  'inventory.needs_meta': 'Necessário {needed} · Reservado {reserved}',
  'inventory.needs_missing': 'Em falta {qty}',
  'inventory.needs_cook': 'Por cozinhar {qty}',
  'inventory.needs_reserved': 'Reservado {qty}',

  // Item form and detail
  'item.new_title': 'Novo artigo',
  'item.edit_title': 'Editar artigo',
  'item.name': 'Nome do artigo',
  'item.name_hint': 'p. ex. Cookies de chocolate — dúzia',
  'item.category': 'Categoria',
  'item.unit_label': 'Unidade',
  'item.unit_hint': 'p. ex. dúzia, bolo, litro',
  'item.unit_helper':
      'Aparece junto às quantidades, por exemplo «12 unidades» ou «0,5 litro».',
  'item.allows_fraction': 'Permitir quantidades decimais',
  'item.allows_fraction_helper':
      'Para artigos medidos por peso ou volume, como 0,5 litro.',
  'item.default_price': 'Preço habitual (opcional)',
  'item.default_price_helper':
      'Preenchido automaticamente ao adicionar este artigo a uma encomenda.',
  'item.archived_banner':
      'Este artigo está arquivado. Não pode ser usado em novas encomendas.',
  'item.archive': 'Arquivar artigo',
  'item.restore': 'Restaurar artigo',
  'item.archive_confirm_title': 'Arquivar este artigo?',
  'item.archive_confirm_body':
      'Os artigos arquivados mantêm-se nas encomendas antigas, mas ficam ocultos em novas encomendas e na entrada de stock.',
  'item.archive_ok': 'Arquivar',
  'item.restore_confirm_title': 'Restaurar este artigo?',
  'item.restore_confirm_body':
      'Ficará novamente disponível para stock e novas encomendas.',
  'item.restore_ok': 'Restaurar',
  'item.saved_snack': 'Artigo guardado.',
  'item.archived_snack': 'Artigo arquivado.',
  'item.restored_snack': 'Artigo restaurado.',
  'item.not_found': 'Artigo não encontrado.',
  'item.stock_empty':
      'Ainda não há stock. Adicione uma quantidade para começar a usar este artigo.',

  // Stock actions
  'stock.add': 'Adicionar stock',
  'stock.add_title': 'Adicionar stock',
  'stock.quantity': 'Quantidade adicionada',
  'stock.total_cost': 'Custo total',
  'stock.total_cost_helper':
      'Quanto lhe custou esta quantidade no total. O custo médio ponderado é atualizado automaticamente.',
  'stock.note': 'Nota (opcional)',
  'stock.note_hint': 'p. ex. Ingredientes do mercado',
  'stock.added_snack': 'Stock adicionado.',
  'stock.correct': 'Corrigir stock',
  'stock.correct_title': 'Corrigir contagem de stock',
  'stock.correct_helper':
      'Indique a quantidade que tem realmente. Serve apenas para corrigir erros de contagem e não altera o lucro.',
  'stock.correct_field': 'Quantidade real',
  'stock.correct_reserved_hint':
      'Reservado para encomendas abertas: {qty} {unit}.',
  'stock.correct_reason': 'Motivo (opcional)',
  'stock.correct_reason_hint': 'p. ex. Correção de contagem',
  'stock.corrected_snack': 'Contagem de stock corrigida.',
  'stock.history': 'Histórico de stock',
  'stock.no_history': 'Ainda não há movimentos de stock.',
  'stock.reserved_for': 'Reservado para encomendas',
  'stock.no_reservations': 'Nada reservado neste momento.',
  'stock.movement_added': 'Stock adicionado',
  'stock.movement_corrected': 'Stock corrigido',
  'stock.movement_delivered': 'Entregue na encomenda {order}',
  'stock.no_cost': 'Sem custo registado',

  // Orders list
  'orders.new': 'Nova encomenda',
  'orders.empty_title': 'Ainda não há encomendas',
  'orders.empty_body':
      'Crie uma encomenda com data de entrega, reserve stock e registe as entregas à medida que acontecem.',
  'orders.empty_no_items_title': 'Comece pelo seu stock',
  'orders.empty_no_items_body':
      'Antes de criar encomendas, adicione em Inventário os cookies, bolos e massas que faz.',
  'orders.go_inventory': 'Adicionar artigos',
  'orders.search_hint': 'Procurar encomendas, clientes, Instagram…',
  'orders.no_results_title': 'Sem encomendas correspondentes',
  'orders.no_results_body': 'Experimente outra pesquisa ou filtro.',
  'orders.create_first': 'Criar a primeira encomenda',
  'orders.still_to_deliver': 'Por entregar: {items}',
  'orders.all_delivered': 'Todos os artigos entregues',

  // Order form / details
  'order.new_title': 'Nova encomenda',
  'order.edit_title': 'Editar encomenda',
  'order.number': 'Encomenda',
  'order.due_date': 'Data de entrega',
  'order.unit_price': 'Preço unitário',
  'order.customer_section': 'Cliente',
  'order.customer_name': 'Nome do cliente',
  'order.customer_name_hint': 'p. ex. Maria Silva',
  'order.instagram': 'Instagram',
  'order.instagram_hint': '@utilizador',
  'order.instagram_helper':
      'Guardado como ligação ao perfil; não é preciso iniciar sessão.',
  'order.link_contact': 'Associar contacto',
  'order.change_contact': 'Alterar contacto',
  'order.unlink_contact': 'Remover contacto',
  'order.contact': 'Contacto',
  'order.contact_helper':
      'Usa o seletor de contactos do telemóvel. Apenas o nome e o número do contacto escolhido ficam guardados neste dispositivo.',
  'order.contact_unlinked': 'Sem contacto associado.',
  'order.notes_hint': 'Alergias, detalhes de recolha, mensagem…',
  'order.items_section': 'Artigos',
  'order.add_item': 'Adicionar artigo',
  'order.no_items_yet':
      'Ainda não há artigos. Adicione pelo menos um artigo à encomenda.',
  'order.no_items_available': 'Adicione primeiro artigos em Inventário.',
  'order.pick_item': 'Escolher artigo',
  'order.add_item_sheet_title': 'Adicionar um artigo',
  'order.add_item_already': 'Adicionado',
  'order.add_item_stock': '{qty} {unit} em stock',
  'order.add_item_no_stock': 'Ainda sem stock',
  'order.line_total': 'Total da linha',
  'order.remove_line': 'Remover artigo',
  'order.lines_locked_note':
      'Os artigos e preços não podem ser alterados depois de registada uma entrega. Se precisar de os editar, anule primeiro as entregas.',
  'order.create': 'Criar encomenda',
  'order.created_snack': 'Encomenda criada.',
  'order.updated_snack': 'Encomenda atualizada.',
  'order.not_found': 'Encomenda não encontrada.',
  'order.deliveries': 'Entregas',
  'order.no_deliveries': 'Ainda não há entregas registadas.',
  'order.delivery_on': 'Entregue a {date}',
  'order.line_ordered': 'Encomendado',
  'order.line_reserved': 'Reservado',
  'order.line_delivered': 'Entregue',
  'order.line_remaining': 'Em falta',
  'order.reserve': 'Reservar',
  'order.reserve_title': 'Reservar stock',
  'order.reserve_field': 'Reservado para esta linha',
  'order.reserve_helper':
      'Em falta {remaining} {unit} · Reservado {reserved} {unit} · Disponível {available} {unit}',
  'order.reserve_max': 'Reservar máximo',
  'order.release_all': 'Libertar tudo',
  'order.save_reservation': 'Guardar reserva',
  'order.reserved_snack': 'Reserva atualizada.',
  'order.no_stock_for_reserve':
      'Não há nada disponível para reservar neste momento.',
  'order.deliver': 'Registar entrega',
  'order.deliver_action': 'Entregar',
  'order.deliver_title': 'Registar entrega',
  'order.deliver_field': 'Quantidade entregue agora',
  'order.deliver_helper':
      'Pode entregar até {max} {unit} agora. Reservado para esta linha: {reserved} {unit}.',
  'order.deliver_all': 'Usar máximo',
  'order.deliver_date': 'Data da entrega',
  'order.delivered_snack': 'Entrega registada.',
  'order.delivered_all_snack':
      'Todos os artigos foram entregues. Conclua a encomenda quando quiser.',
  'order.more_than_max': 'Pode entregar no máximo {max} {unit} neste momento.',
  'order.no_stock_to_deliver': 'Não há stock disponível para entregar.',
  'order.undo_last': 'Anular última entrega',
  'order.undo_confirm_title': 'Anular a última entrega?',
  'order.undo_confirm_body':
      '{qty} {unit} de {item} voltam para o stock e a entrega é removida.',
  'order.undo_ok': 'Anular entrega',
  'order.undo_snack': 'Última entrega anulada.',
  'order.close': 'Concluir encomenda',
  'order.close_confirm_title': 'Concluir esta encomenda?',
  'order.close_confirm_body':
      'A encomenda fica só de leitura e as reservas restantes são libertadas. As vendas e o lucro finais não mudam.',
  'order.close_with_remainder': 'Concluir com o restante por entregar',
  'order.close_with_remainder_title': 'Concluir com artigos por entregar?',
  'order.close_with_remainder_body':
      'Os artigos restantes são cancelados e as respetivas reservas libertadas. Apenas os artigos entregues contam para vendas e lucro.',
  'order.close_ok': 'Concluir encomenda',
  'order.closed_snack': 'Encomenda concluída.',
  'order.cancel': 'Cancelar encomenda',
  'order.cancel_confirm_title': 'Cancelar esta encomenda?',
  'order.cancel_confirm_body':
      'Todas as reservas são libertadas. Esta ação não pode ser anulada.',
  'order.cancel_ok': 'Cancelar encomenda',
  'order.keep_order': 'Manter encomenda',
  'order.cancelled_snack': 'Encomenda cancelada.',
  'order.closed_banner': 'Concluída a {date}',
  'order.cancelled_banner': 'Cancelada a {date}',
  'order.closed_short_note':
      'Concluída com artigos por entregar. Apenas os artigos entregues contam para os valores finais.',
  'order.no_due_date': 'Sem data de entrega',

  // Order totals
  'totals.projected_profit': 'Lucro previsto',
  'totals.profit': 'Lucro',
  'totals.final_caption': 'Valores finais desta encomenda.',
  'totals.all_delivered_caption':
      'Todos os artigos foram entregues. Estes valores são finais.',
  'totals.projected_actual_caption': 'Inclui {actual} de lucro já entregue.',
  'totals.estimate_caption': 'Com base no custo médio atual do stock.',
  'totals.estimate_unavailable':
      'Adicione stock para os artigos restantes para ver a estimativa de custo.',
  'totals.order_value': 'Valor da encomenda',
  'totals.order_value_partial_caption':
      '{delivered} entregue · {remaining} por entregar',
  'totals.sales': 'Vendas entregues',
  'totals.cost': 'Custo',
  'totals.cost_partial_caption': '{actual} real · {estimated} estimado',
  'totals.profit_so_far': 'Lucro até agora',
  'totals.profit_so_far_caption':
      'Vendas entregues menos o respetivo custo de stock.',
  'totals.no_items': 'Esta encomenda não tem artigos.',

  // Calendar
  'calendar.prev_month': 'Mês anterior',
  'calendar.next_month': 'Mês seguinte',
  'calendar.day_orders': 'Encomendas em {date}',
  'calendar.no_orders_day': 'Não há encomendas para este dia.',
  'calendar.no_orders_month': 'Não há encomendas com entrega em {month}.',
  'calendar.orders_due.one': '{count} encomenda com entrega em {month}',
  'calendar.orders_due.other': '{count} encomendas com entrega em {month}',
  'calendar.empty_hint':
      'As encomendas aparecem na data de entrega. Mude de mês com as setas acima.',
  'calendar.day_semantics': '{date}: {count} encomendas',

  // Reports
  'reports.prev_month': 'Mês anterior',
  'reports.next_month': 'Mês seguinte',
  'reports.profit': 'Lucro bruto',
  'reports.loss': 'Prejuízo bruto',
  'reports.sales': 'Vendas entregues',
  'reports.cost': 'Custo das vendas',
  'reports.margin': 'Margem',
  'reports.basis_note':
      'Vendas e custo contam no dia em que os artigos são entregues. Encomendas abertas só entram quando forem entregues.',
  'reports.by_item': 'Por artigo',
  'reports.no_sales': 'Sem entregas neste mês',
  'reports.no_sales_hint':
      'Registe uma entrega numa encomenda e as vendas, o custo e o lucro aparecerão aqui.',
  'reports.item_line': 'Vendas {sales} · Custo {cost}',
  'reports.no_margin': '—',

  // Settings
  'settings.language': 'Idioma',
  'settings.language_note': 'Muda toda a aplicação de imediato.',
  'settings.language_system': 'Seguir o dispositivo',
  'settings.language_en': 'English',
  'settings.language_pt': 'Português (Portugal)',
  'settings.backup_section': 'Cópia de segurança e exportação',
  'settings.backup_title': 'Cópia de segurança',
  'settings.backup_body':
      'Guarde num ficheiro todo o stock, encomendas e definições. Mantenha-o em local seguro — inclui dados de contacto de clientes e não está encriptado.',
  'settings.create_backup': 'Criar cópia de segurança',
  'settings.restore_backup': 'Restaurar cópia',
  'settings.last_backup': 'Última cópia: {date}',
  'settings.never_backed_up': 'Ainda sem cópias',
  'settings.backup_ready': 'Cópia pronta. Escolha onde a guardar.',
  'settings.backup_failed': 'Não foi possível criar a cópia de segurança.',
  'settings.restore_confirm_title': 'Restaurar esta cópia?',
  'settings.restore_confirm_body':
      'Isto substitui todos os dados deste telemóvel pela cópia de {date}: {items}, {orders} e {deliveries}. Não pode ser anulado.',
  'settings.restore_confirm_ok': 'Substituir dados',
  'settings.restore_success': 'Cópia restaurada.',
  'settings.restore_invalid':
      'Esse ficheiro não é uma cópia de segurança válida do Sweet Whisk.',
  'settings.restore_failed': 'Não foi possível restaurar a cópia.',
  'settings.restore_pick_title': 'Escolher ficheiro de cópia',
  'settings.export_section': 'Exportações CSV',
  'settings.export_hint':
      'Ficheiros prontos para folhas de cálculo, como Excel, Numbers ou Google Sheets. Use o CSV para relatórios e a cópia de segurança para restaurar os dados.',
  'settings.export_orders': 'Encomendas',
  'settings.export_orders_desc':
      'Uma linha por artigo da encomenda, com quantidades encomendadas, reservadas, entregues e em falta, mais preço, custo e lucro.',
  'settings.export_inventory': 'Inventário',
  'settings.export_inventory_desc':
      'Stock em mão, reservado e disponível, custo médio, valor em stock e preço habitual.',
  'settings.export_monthly': 'Valores mensais',
  'settings.export_monthly_desc':
      'Vendas, custo das vendas e lucro bruto de cada mês com entregas.',
  'settings.export_ready': 'CSV pronto. Escolha onde o guardar.',
  'settings.export_failed': 'Não foi possível criar o ficheiro CSV.',
  'settings.about_section': 'Sobre',
  'settings.version': 'Versão {version} ({build})',
  'settings.local_only':
      'Os dados da sua loja ficam neste telemóvel. Sem conta, sem nuvem.',
  'settings.about_body':
      'O Sweet Whisk ajuda a controlar o stock, reservá-lo para encomendas e ver o lucro do que entrega.',

  // App updates (Android)
  'updates.section_title': 'Atualizações da app',
  'updates.installed': 'Versão instalada: {version} ({build})',
  'updates.description':
      'Verifica se há uma versão Android mais recente nas versões públicas do GitHub. Os dados da sua loja ficam neste telemóvel.',
  'updates.check': 'Procurar atualizações',
  'updates.checking': 'A procurar atualizações…',
  'updates.up_to_date': 'Tem a versão mais recente.',
  'updates.never_checked': 'Ainda não verificada',
  'updates.last_checked': 'Última verificação: {date}',
  'updates.available_title': 'Atualização disponível',
  'updates.version_available': 'Versão {version}',
  'updates.release_notes': 'Notas da versão',
  'updates.download_size': 'Tamanho da transferência: {size}',
  'updates.size_mb': '{size} MB',
  'updates.download_and_install': 'Transferir e instalar',
  'updates.downloading': 'A transferir… {received} de {total}',
  'updates.downloading_received': 'A transferir… {received}',
  'updates.downloaded_verified': 'Transferida e verificada.',
  'updates.install': 'Instalar atualização',
  'updates.allow_installs': 'Permitir instalações',
  'updates.permission_needed':
      'O Android precisa da sua permissão para instalar atualizações. Toque em «Permitir instalações», ative «Permitir desta origem» e volte aqui.',
  'updates.installer_opened': 'Confirme a instalação na janela do Android.',
  'updates.auto_check': 'Verificar automaticamente',
  'updates.auto_check_hint': 'Uma vez por dia, ao abrir a aplicação.',
  'updates.try_again': 'Tentar novamente',

  // CSV column labels
  'csv.orders.order': 'Encomenda',
  'csv.orders.status': 'Estado da encomenda',
  'csv.orders.fulfilment': 'Estado de entrega',
  'csv.orders.due_date': 'Data de entrega',
  'csv.orders.customer': 'Cliente',
  'csv.orders.contact': 'Nome do contacto',
  'csv.orders.contact_phone': 'Telefone do contacto',
  'csv.orders.instagram': 'Instagram',
  'csv.orders.item': 'Artigo',
  'csv.orders.unit': 'Unidade',
  'csv.orders.ordered': 'Qtd. encomendada',
  'csv.orders.reserved': 'Qtd. reservada',
  'csv.orders.delivered': 'Qtd. entregue',
  'csv.orders.unfulfilled': 'Qtd. em falta',
  'csv.orders.unit_price': 'Preço unitário (EUR)',
  'csv.orders.delivered_value': 'Valor entregue (EUR)',
  'csv.orders.delivered_cost': 'Custo entregue (EUR)',
  'csv.orders.delivered_profit': 'Lucro entregue (EUR)',
  'csv.inventory.item': 'Artigo',
  'csv.inventory.category': 'Categoria',
  'csv.inventory.unit': 'Unidade',
  'csv.inventory.on_hand': 'Em stock',
  'csv.inventory.reserved': 'Reservado',
  'csv.inventory.available': 'Disponível',
  'csv.inventory.avg_unit_cost': 'Custo médio unitário (EUR)',
  'csv.inventory.stock_value': 'Valor em stock (EUR)',
  'csv.inventory.default_price': 'Preço habitual (EUR)',
  'csv.inventory.archived': 'Arquivado',
  'csv.monthly.month': 'Mês',
  'csv.monthly.sales': 'Vendas entregues (EUR)',
  'csv.monthly.cost': 'Custo das vendas (EUR)',
  'csv.monthly.profit': 'Lucro bruto (EUR)',
  'csv.monthly.margin': 'Margem (%)',

  // Form validation
  'validation.required': 'Obrigatório',
  'validation.invalid_quantity': 'Introduza uma quantidade válida',
  'validation.whole_quantity': 'Use apenas unidades inteiras',
  'validation.quantity_positive': 'A quantidade tem de ser superior a zero',
  'validation.invalid_price': 'Introduza um preço válido',
  'validation.invalid_instagram':
      'Introduza um nome de utilizador do Instagram válido',
  'validation.too_long': 'Demasiado longo',
  'validation.deliver_max':
      'Pode entregar no máximo {max} {unit} neste momento.',
  'validation.reserve_max': 'Pode reservar no máximo {max} {unit}.',
  'validation.correct_min':
      'Tem de ser pelo menos {min} {unit}, reservado para encomendas abertas.',

  // Business-rule errors
  'error.name_required': 'Indique um nome para o artigo.',
  'error.unit_required': 'Indique a unidade.',
  'error.invalid_price': 'Introduza um preço válido.',
  'error.text_too_long': 'Esse texto é demasiado longo.',
  'error.fraction_required':
      'Este artigo é usado com quantidades decimais, por isso as casas decimais têm de continuar permitidas.',
  'error.item_not_found': 'Artigo não encontrado.',
  'error.order_not_found': 'Encomenda não encontrada.',
  'error.line_not_found': 'Linha da encomenda não encontrada.',
  'error.item_archived': 'Este artigo está arquivado.',
  'error.invalid_quantity': 'Introduza uma quantidade válida.',
  'error.no_change': 'Nada foi alterado.',
  'error.stock_below_reserved':
      'Parte deste stock está reservada para encomendas abertas. Liberte-a primeiro ou mantenha pelo menos a quantidade reservada.',
  'error.empty_order': 'Adicione pelo menos um artigo à encomenda.',
  'error.duplicate_item': 'Cada artigo só pode aparecer uma vez na encomenda.',
  'error.invalid_instagram':
      'Introduza um nome de utilizador do Instagram válido.',
  'error.order_not_open': 'Só é possível alterar encomendas abertas.',
  'error.exceeds_remaining': 'Essa quantidade é superior à que falta entregar.',
  'error.insufficient_stock':
      'Não há stock não reservado suficiente. Liberte stock de outras encomendas ou adicione stock primeiro.',
  'error.cannot_cancel_fulfilled':
      'Esta encomenda já tem entregas. Conclua-a com o restante por entregar.',
  'error.no_fulfillment_to_undo': 'Não há entregas para anular.',
  'error.item_has_stock':
      'Use ou corrija o stock restante antes de arquivar este artigo.',
  'error.item_has_allocations':
      'Liberte o stock reservado deste artigo antes de o arquivar.',
  'error.item_has_open_orders':
      'Este artigo ainda é usado numa encomenda aberta.',
  'error.invalid_backup':
      'Esse ficheiro não é uma cópia de segurança válida do Sweet Whisk.',
  'error.not_found': 'Não encontrado.',
  'error.contacts_unavailable':
      'O seletor de contactos só está disponível no Android e no iPhone.',
  'error.contact_pick_failed': 'Não foi possível abrir os contactos.',
  'error.share_failed': 'Não foi possível abrir o menu de partilha.',
  'error.open_link_failed': 'Não foi possível abrir essa ligação.',
  'error.file_pick_failed': 'Não foi possível abrir o seletor de ficheiros.',
  'error.file_read_failed': 'Não foi possível ler esse ficheiro.',
  'error.update_network':
      'Não foi possível contactar o GitHub. Verifique a ligação à internet e tente novamente.',
  'error.update_rate_limited':
      'O GitHub está a limitar os pedidos de atualização neste momento. Tente novamente dentro de momentos.',
  'error.update_server':
      'O GitHub devolveu uma resposta inesperada. Tente novamente mais tarde.',
  'error.update_invalid_release':
      'A versão mais recente no GitHub ainda não é uma atualização válida.',
  'error.update_download':
      'Não foi possível transferir a atualização. Tente novamente.',
  'error.update_checksum':
      'A atualização transferida falhou a verificação de integridade e não foi instalada.',
  'error.update_storage':
      'Não foi possível guardar a atualização neste telemóvel. Verifique o espaço livre e tente novamente.',
  'error.update_install_failed':
      'O Android não conseguiu abrir o instalador de atualizações. Tente novamente.',
  'error.update_not_supported':
      'As atualizações integradas só estão disponíveis no Android.',
};
