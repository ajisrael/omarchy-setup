return {
  {
    '3rd/image.nvim',
    build = false,
    opts = {
      backend = 'sixel',
      integrations = {
        markdown = {
          enabled = true,
          sizing_strategy = 'auto',
          download_remote_images = true,
          clear_in_insert_mode = true,
        },
        neorg = {
          enabled = true,
          download_remote_images = true,
          clear_in_insert_mode = true,
        },
        html = {
          enabled = false,
        },
        css = {
          enabled = false,
        },
      },
      max_width_window_percentage = nil,
      max_height_window_percentage = 50,
      window_overlap_clear_enabled = true,
      window_overlap_clear_ft_ignore = { 'cmp_menu', 'cmp_docs', '' },
      editor_only_render_when_focused = false,
      tmux_show_only_in_active_window = true,
      hijack_file_patterns = { '*.png', '*.jpg', '*.jpeg', '*.gif', '*.webp', '*.avif' },
    },
  },
}
