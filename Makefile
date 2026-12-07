.PHONY: build app install test diagnose run clean
build:
	./scripts/build.sh
app:
	./scripts/build-app.sh
install:
	./scripts/install-app.sh
test:
	./scripts/test.sh
diagnose: build
	.build/native/w4c0m --diagnose
run: build
	.build/native/w4c0m --run
clean:
	rm -rf .build dist
