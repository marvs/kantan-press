require "rake"

# Runs the app's own rake tasks inside the spec process and captures what
# they print, so an operator-facing task is tested like any other code.
module RakeHelpers
  Run = Struct.new(:out, :err, :aborted, keyword_init: true)

  # Loading a task file twice appends a second copy of every action to the
  # same task, so each one would then run twice. Load once per process.
  def self.load_tasks
    return if @loaded

    Rails.application.load_tasks
    @loaded = true
  end

  # Returns what the task wrote to stdout and stderr, and abort's message if
  # it called abort (nil otherwise). abort raises SystemExit, which would end
  # the whole spec run if it escaped.
  def run_task(name, *args)
    RakeHelpers.load_tasks
    out = StringIO.new
    err = StringIO.new
    original = [ $stdout, $stderr ]
    $stdout = out
    $stderr = err
    aborted = nil

    begin
      task = Rake::Task[name]
      task.reenable
      task.invoke(*args)
    rescue SystemExit => e
      aborted = e.message
    ensure
      $stdout, $stderr = original
    end

    Run.new(out: out.string, err: err.string, aborted: aborted)
  end
end

RSpec.configure do |config|
  config.include RakeHelpers, file_path: %r{spec/tasks/}
end
