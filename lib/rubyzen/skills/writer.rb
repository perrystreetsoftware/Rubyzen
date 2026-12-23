require 'fileutils'
require 'pathname'

module Rubyzen
  module Skills
    # Writes the files of a skill to its folder, or compares them with the folder.
    #
    # The generator owns the skill folder: the writer removes every file that the generation
    # did not produce. So that it does not delete a skill that a person wrote, the writer does not
    # change a folder whose +SKILL.md+ does not contain {Renderer::GENERATED_MARKER}.
    #
    # Files whose name starts with a dot (for example +.DS_Store+) are not part of the skill.
    # The writer does not remove them, and {#changes} does not report them.
    class Writer
      # What {#write} changed, as paths relative to the skill folder.
      Summary = Struct.new(:written, :unchanged, :removed, keyword_init: true)

      # @param skill_path [String] the absolute path of the skill folder
      def initialize(skill_path)
        @skill_path = skill_path
      end

      # Writes the files that changed and removes the files that the generation did not produce.
      #
      # @param files [Hash{String => String}] the content of each file, by relative path
      # @return [Summary]
      # @raise [Rubyzen::Skills::Error] if the folder was not generated, or a file cannot be written
      def write(files)
        check_ownership
        check_links(files)
        summary = Summary.new(written: [], unchanged: [], removed: [])
        files.each do |relative_path, content|
          path = path_of(relative_path)
          if File.file?(path) && File.binread(path) == content.b
            summary.unchanged << relative_path
          else
            write_file(path, content)
            summary.written << relative_path
          end
        end
        stale_files(files).each do |relative_path|
          File.delete(path_of(relative_path))
          summary.removed << relative_path
        end
        remove_empty_directories
        summary
      rescue SystemCallError => e
        raise Error, "cannot update the skill in #{@skill_path}: #{e.message}"
      end

      # Compares the files with the skill folder and changes nothing.
      #
      # @param files [Hash{String => String}] the content of each file, by relative path
      # @return [Array<String>] one line for each difference, e.g. +"update SKILL.md"+; empty
      #   when the folder is current
      def changes(files)
        changed = files.filter_map do |relative_path, content|
          path = path_of(relative_path)
          if !File.file?(path)
            "create #{relative_path}"
          elsif File.binread(path) != content.b
            "update #{relative_path}"
          end
        end
        changed + stale_files(files).map { |relative_path| "remove #{relative_path}" }
      rescue SystemCallError => e
        raise Error, "cannot read the skill in #{@skill_path}: #{e.message}"
      end

      private

      def check_ownership
        return unless File.exist?(@skill_path)
        raise Error, "#{@skill_path} is not a directory" unless File.directory?(@skill_path)

        skill_file = File.join(@skill_path, 'SKILL.md')
        generated = File.file?(skill_file) && File.read(skill_file).include?(Renderer::GENERATED_MARKER)
        return if generated || existing_files.empty?

        raise Error, "#{@skill_path} contains a skill that rubyzen-skills did not generate. " \
                     'Set another `skills.name` in .rubyzen.yml, or remove the folder.'
      end

      # A symbolic link in the skill folder, such as +references+, could point to another folder.
      # The writer would then change files that do not belong to the skill.
      def check_links(files)
        folders = files.keys.flat_map { |file| Pathname(file).dirname.descend.map(&:to_s) }.uniq - ['.']
        link = folders.find { |folder| File.symlink?(path_of(folder)) }
        return unless link

        raise Error, "#{path_of(link)} is a symbolic link. Remove it, so that rubyzen-skills changes only the skill folder."
      end

      def existing_files
        return [] unless File.directory?(@skill_path)

        Dir.glob('**/*', base: @skill_path)
           .select { |relative_path| File.file?(File.join(@skill_path, relative_path)) }
      end

      def stale_files(files)
        (existing_files - files.keys).sort
      end

      def path_of(relative_path)
        if relative_path.start_with?('/') || relative_path.split('/').include?('..')
          raise Error, "refusing to write outside the skill folder: #{relative_path}"
        end

        File.join(@skill_path, relative_path)
      end

      # Writes a temporary file and renames it, so that an interrupted run leaves no partial file.
      # EXCL fails when the temporary file exists, also as a symbolic link to another file.
      def write_file(path, content)
        FileUtils.mkdir_p(File.dirname(path))
        temporary = "#{path}.#{Process.pid}.tmp"
        created = false
        File.open(temporary, File::WRONLY | File::CREAT | File::EXCL | File::BINARY) do |file|
          created = true
          file.write(content)
        end
        File.rename(temporary, path)
        created = false
      ensure
        FileUtils.rm_f(temporary) if created
      end

      def remove_empty_directories
        Dir.glob('**/', base: @skill_path).sort_by { |directory| -directory.count('/') }.each do |directory|
          path = File.join(@skill_path, directory)
          Dir.rmdir(path) if Dir.empty?(path)
        end
      end
    end
  end
end
