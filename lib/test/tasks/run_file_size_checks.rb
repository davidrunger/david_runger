require Rails.root.join('app/poros/track_asset_sizes.rb')

class Test::Tasks::RunFileSizeChecks < Pallets::Task
  prepend Memoization
  include Test::TaskHelpers

  # file size constraints in kibibytes (KiB)
  CONSTRAINTS = {
    'charts*.js' => (308..318),
    'check_ins*.css' => (10..15),
    'check_ins*.js' => (228..238),
    'check_ins_index*.js' => (5..15),
    'ci_step_gantt_charts*.js' => (278..288),
    'comments*.css' => (0..10),
    'comments*.js' => (382..392),
    'copy_to_clipboard*.css' => (0..10),
    'copy_to_clipboard*.js' => (2..12),
    'emoji_picker*.css' => (8..18),
    'emoji_picker*.js' => (358..368),
    'google_sign_in_button*.js' => (1..11),
    'groceries*.css' => (98..108),
    'groceries*.js' => (501..511),
    'home*.css' => (13..23),
    'home*.js' => (261..271),
    'logs*.css' => (109..119),
    'logs*.js' => (845..855),
    'model_graph*.js' => (604..614),
    'model_graph*.css' => (2..12),
    'styles*.css' => (20..30),
    'test_styles*.css' => (0..10),
    'ujs*.js' => (10..20),
    'vue_playground*.css' => (0..10),
    'vue_playground*.js' => (77..87),
    'workout*.css' => (47..57),
    'workout*.js' => (261..271),
  }.freeze

  def run
    run_ruby_code(
      task_description: self.class.name,
      success_check: lambda do
        unspecified_files.none? &&
          nonexistent_files.none? &&
          file_size_violations.none?
      end,
      on_failure: -> { record_file_size_check_failures },
      failure_message: -> { file_size_check_failure_message },
    ) do
      puts("Bundle sizes (in KiB): #{assets_and_size_in_kib.inspect}")
    end
  end

  private

  memoize \
  def tracker
    TrackAssetSizes.new
  end

  memoize \
  def assets_and_size_in_kib
    tracker.
      track_all_asset_sizes(dry_run: true).
      transform_values { it.fdiv(1024).round(2) }
  end

  memoize \
  def file_size_violations
    assets_and_size_in_kib.reject do |asset_name, file_size_in_kib|
      constraint = CONSTRAINTS[asset_name]
      constraint && constraint.cover?(file_size_in_kib)
    end
  end

  memoize \
  def readable_file_size_violations
    file_size_violations.map do |file_name, actual_size|
      constraint = CONSTRAINTS[file_name]
      if constraint.nil?
        next
      end

      <<~LOG.squish
        `#{file_name}` is supposed to be #{constraint.first}-#{constraint.last} KiB,
        but it is #{actual_size} KiB
      LOG
    end.join(', ')
  end

  memoize \
  def unspecified_files
    assets_and_size_in_kib.keys - CONSTRAINTS.keys
  end

  memoize \
  def nonexistent_files
    CONSTRAINTS.keys - assets_and_size_in_kib.keys
  end

  def file_size_check_failure_message
    [
      file_size_violations_message,
      unspecified_files_message,
      nonexistent_files_message,
    ].compact.join(' ')
  end

  def file_size_violations_message
    if file_size_violations.any?
      <<~LOG.squish
        There are file size violations in #{self.class.name}! #{readable_file_size_violations}.
      LOG
    end
  end

  def unspecified_files_message
    if unspecified_files.any?
      <<~LOG.squish
        There are asset(s) (#{unspecified_files}) that lack
        file size constraints specified in #{self.class.name}!
      LOG
    end
  end

  def nonexistent_files_message
    if nonexistent_files.any?
      <<~LOG.squish
        There are assets (#{nonexistent_files}) specified in
        #{self.class.name} that don't correspond to actual files!
      LOG
    end
  end

  def record_file_size_check_failures
    file_size_violations.each do |glob, actual_file_size|
      record_failed_command("#{glob} size #{actual_file_size} is not in #{CONSTRAINTS[glob]}")
    end

    if unspecified_files.any?
      record_failed_command("missing file size constraint(s) for #{unspecified_files}")
    end

    if nonexistent_files.any?
      record_failed_command("missing file(s) #{nonexistent_files}")
    end
  end
end
