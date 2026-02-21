build:
	swiftc -O -o src/dark-mode-watcher src/dark-mode-watcher.swift

clean:
	rm -f src/dark-mode-watcher

test:
	bash test/run.sh
