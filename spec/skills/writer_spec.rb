require 'spec_helper'

RSpec.describe Rubyzen::Skills::Writer, :skills do
  let(:skill_path) { File.join(project_root, 'skills/rubyzen') }
  let(:writer) { described_class.new(skill_path) }
  let(:skill) { "---\nname: rubyzen\n---\n#{Rubyzen::Skills::Renderer::GENERATED_MARKER} -->\n" }
  let(:files) { { 'SKILL.md' => skill, 'references/models.md' => "# models\n" } }

  it 'writes the files and reports them' do
    summary = writer.write(files)

    expect(summary.written).to eq(%w[SKILL.md references/models.md])
    expect(read_project_file('skills/rubyzen/references/models.md')).to eq("# models\n")
  end

  it 'does not rewrite a file that did not change' do
    writer.write(files)

    summary = writer.write(files.merge('references/models.md' => "# models v2\n"))

    expect(summary.unchanged).to eq(['SKILL.md'])
    expect(summary.written).to eq(['references/models.md'])
  end

  it 'removes stale files and empty folders, but not the files of the operating system' do
    writer.write(files.merge('references/repos.md' => "# repos\n", 'references/repos/old.md' => "# old\n"))
    write_project_file('skills/rubyzen/.DS_Store', '')

    summary = writer.write(files)

    expect(summary.removed).to eq(%w[references/repos.md references/repos/old.md])
    expect(writer.changes(files)).to be_empty
    expect(File.exist?(File.join(skill_path, '.DS_Store'))).to be(true)
    expect(File.exist?(File.join(skill_path, 'references/repos'))).to be(false)
  end

  it 'reports the changes without writing in check mode' do
    writer.write(files.merge('references/repos.md' => "# repos\n"))

    changes = writer.changes(files.merge('references/models.md' => "# new\n", 'references/core.md' => "# core\n"))

    expect(changes).to eq(['update references/models.md', 'create references/core.md', 'remove references/repos.md'])
    expect(read_project_file('skills/rubyzen/references/models.md')).to eq("# models\n")
  end

  it 'reports no changes when the skill files are up to date' do
    writer.write(files)

    expect(writer.changes(files)).to be_empty
  end

  it 'does not replace a skill that it did not generate' do
    write_project_file('skills/rubyzen/SKILL.md', "---\nname: rubyzen\n---\nWritten by hand.\n")

    expect { writer.write(files) }.to raise_error(Rubyzen::Skills::Error, /did not generate/)
    expect(read_project_file('skills/rubyzen/SKILL.md')).to include('Written by hand.')
  end

  it 'does not write into a folder with other files' do
    write_project_file('skills/rubyzen/notes.md', 'notes')

    expect { writer.write(files) }.to raise_error(Rubyzen::Skills::Error, /did not generate/)
  end

  it 'does not write through a symbolic link in the skill folder' do
    outside = write_project_file('outside/models.md', 'precious')
    write_project_file('skills/rubyzen/SKILL.md', skill)
    File.symlink(File.dirname(outside), File.join(skill_path, 'references'))

    expect { writer.write(files) }.to raise_error(Rubyzen::Skills::Error, /references is a symbolic link/)
    expect(File.read(outside)).to eq('precious')
  end

  it 'does not write through a symbolic link that has the name of its temporary file' do
    outside = write_project_file('outside/notes.md', 'precious')
    write_project_file('skills/rubyzen/SKILL.md', skill)
    link = File.join(skill_path, "SKILL.md.#{Process.pid}.tmp")
    File.symlink(outside, link)

    expect { writer.write(files.merge('SKILL.md' => "#{skill}new\n")) }.to raise_error(Rubyzen::Skills::Error, /File exists/)
    expect(File.read(outside)).to eq('precious')
    expect(File.symlink?(link)).to be(true)
    expect(File.symlink?(File.join(skill_path, 'SKILL.md'))).to be(false)
  end

  it 'writes into an empty folder' do
    FileUtils.mkdir_p(skill_path)

    expect(writer.write(files).written.size).to eq(2)
  end

  it 'refuses paths outside the skill folder' do
    expect { writer.write('../escape.md' => 'x') }.to raise_error(Rubyzen::Skills::Error, /outside the skill folder/)
  end
end
