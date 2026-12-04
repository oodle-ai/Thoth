const fs = require('fs')
const process = require('process')
const { spawn, spawnSync } = require('child_process');

// Observability must never block the job it observes. When the setup does
// not finish in this time, stop it, undo what it changed, and let the job
// continue without traces.
const SETUP_TIMEOUT_MS = 5 * 60 * 1000;

function run(executable, args = []) {
  if (process.platform != 'linux') return Promise.resolve();
  return new Promise((resolve, reject) => {
    // Own process group, so that a timeout can stop the background jobs too.
    const childProcess = spawn(
      executable,
      args,
      { cwd: __dirname, stdio: 'inherit', detached: true }
    );
    const timer = setTimeout(() => {
      giveUp(childProcess.pid);
      resolve(0);
    }, SETUP_TIMEOUT_MS);
    childProcess.on(
      'close',
      code => { clearTimeout(timer); code == 0 ? resolve(code) : reject(code); }
    );
    childProcess.on('error', error => { clearTimeout(timer); reject(new Error(error)); });
  });
}

function giveUp(pid) {
  console.log(`::warning::OpenTelemetry setup did not finish in ${SETUP_TIMEOUT_MS / 1000}s. The job continues without traces.`);
  // Some setup commands run with sudo, so stop the group with sudo.
  spawnSync('sudo', [ 'kill', '-9', '--', '-' + pid ], { stdio: 'inherit' });
  // The setup moves the node and docker binaries and puts wrappers in their
  // place. Wrappers without a running SDK can make later steps fail.
  spawnSync('/bin/bash', [ __dirname + '/restore.sh' ], { cwd: __dirname, stdio: 'inherit' });
  // Drop the PATH and environment changes, so later steps use the real
  // shells. Tell the post step that there is nothing to shut down.
  for (const file of [ process.env.GITHUB_PATH, process.env.GITHUB_ENV ]) {
    if (file) fs.writeFileSync(file, '');
  }
  if (process.env.GITHUB_STATE) fs.writeFileSync(process.env.GITHUB_STATE, 'skipped=true\n');
}

run('/bin/bash', [ '-e', __dirname + '/inject_and_init.sh' ])
  .then(() => process.exit(0))
  .catch(err => {
    console.error('Initialization failed:', err);
    process.exit(1);
  });
