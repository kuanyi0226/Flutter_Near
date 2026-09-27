allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

// nsfw_detect 2.7.1 額外宣告了無版本的 flutter_embedding_debug:+，
// 導致 release build 也嘗試從遠端解析 debug embedding 而失敗。
// Flutter Gradle Plugin 會依 build type 自動加入正確版本，因此只移除
// 套件內這筆錯誤且重複的依賴，不影響 Flutter 自動注入的 embedding。
subprojects {
    if (name == "nsfw_detect") {
        configurations.configureEach {
            withDependencies {
                removeIf {
                    it.group == "io.flutter" &&
                        it.name == "flutter_embedding_debug" &&
                        it.version == "+"
                }
            }
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
